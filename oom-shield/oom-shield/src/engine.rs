use crate::model::BackpressureStatus;
use oom_shield_common::{
    CgroupPressureState, RECOMMEND_CGROUP_ID, RECOMMEND_SERVICE_PORT, TCP_WINDOW_DEFAULT,
    TCP_WINDOW_FREEZE,
};
use std::collections::HashMap;

#[allow(dead_code)]
#[derive(Debug, Clone)]
pub struct MonitoredService {
    pub cgroup_id: u64,
    pub name: String,
    pub port: u16,
}

#[allow(dead_code)]
#[derive(Debug, Clone, Default)]
pub struct EngineMetrics {
    pub total_direct_reclaims: u64,
    pub total_oom_kills_prevented: u64,
    pub total_packets_throttled: u64,
    pub active_throttled_containers: usize,
}

#[allow(dead_code)]
pub struct OomShieldEngine {
    pub monitored_cgroups: HashMap<u64, MonitoredService>,
    pub pressure_states: HashMap<u64, CgroupPressureState>,
    pub total_direct_reclaims: u64,
    pub total_oom_kills_prevented: u64,
    pub total_packets_throttled: u64,
}

impl Default for OomShieldEngine {
    fn default() -> Self {
        let mut monitored_cgroups = HashMap::new();
        // Register default recommend-service (PyTorch / MMoE / Qdrant)
        monitored_cgroups.insert(
            RECOMMEND_CGROUP_ID,
            MonitoredService {
                cgroup_id: RECOMMEND_CGROUP_ID,
                name: "recommend-service".to_string(),
                port: RECOMMEND_SERVICE_PORT,
            },
        );

        Self {
            monitored_cgroups,
            pressure_states: HashMap::new(),
            total_direct_reclaims: 0,
            total_oom_kills_prevented: 0,
            total_packets_throttled: 0,
        }
    }
}

#[allow(dead_code)]
impl OomShieldEngine {
    pub fn new() -> Self {
        Self::default()
    }

    /// Dynamically register a container cgroup for active OOM-Shield protection
    pub fn register_service(&mut self, cgroup_id: u64, name: &str, port: u16) {
        self.monitored_cgroups.insert(
            cgroup_id,
            MonitoredService {
                cgroup_id,
                name: name.to_string(),
                port,
            },
        );
    }

    /// Dynamically unregister a terminated container
    pub fn unregister_service(&mut self, cgroup_id: u64) {
        self.monitored_cgroups.remove(&cgroup_id);
        self.pressure_states.remove(&cgroup_id);
    }

    pub fn is_monitored(&self, cgroup_id: u64) -> bool {
        self.monitored_cgroups.contains_key(&cgroup_id)
    }

    /// Process tracepoint:mm_vmscan_direct_reclaim_begin
    /// Enforces TCP Window Freeze (window = 0) to halt incoming gateway traffic
    pub fn handle_direct_reclaim_begin(
        &mut self,
        cgroup_id: u64,
        _pid: u32,
        _comm: &str,
    ) -> (BackpressureStatus, u16) {
        if !self.is_monitored(cgroup_id) {
            return (BackpressureStatus::Normal, TCP_WINDOW_DEFAULT);
        }

        self.total_direct_reclaims += 1;
        self.total_oom_kills_prevented += 1;

        let entry = self.pressure_states.entry(cgroup_id).or_insert(CgroupPressureState {
            cgroup_id,
            throttled: 0,
            direct_reclaim_count: 0,
            last_reclaim_start_ns: 0,
            last_reclaim_duration_ns: 0,
            target_window_size: TCP_WINDOW_DEFAULT,
            pad: [0; 6],
        });

        entry.throttled = 1;
        entry.direct_reclaim_count += 1;
        entry.target_window_size = TCP_WINDOW_FREEZE;

        (BackpressureStatus::ThrottledZeroWindow, TCP_WINDOW_FREEZE)
    }

    /// Process tracepoint:mm_vmscan_direct_reclaim_end
    /// Restores standard TCP Window Size (65535) once memory pressure drops
    pub fn handle_direct_reclaim_end(
        &mut self,
        cgroup_id: u64,
        _pid: u32,
        _comm: &str,
    ) -> (BackpressureStatus, u16) {
        if let Some(state) = self.pressure_states.get_mut(&cgroup_id) {
            state.throttled = 0;
            state.target_window_size = TCP_WINDOW_DEFAULT;
        }

        (BackpressureStatus::Normal, TCP_WINDOW_DEFAULT)
    }

    /// Intercept outgoing TCP packet (TC classifier actuator).
    /// If container is under direct reclaim, rewrite window size to 0.
    pub fn intercept_tcp_packet(
        &mut self,
        cgroup_id: u64,
        _src_port: u16,
        _dst_port: u16,
        original_window: u16,
    ) -> (u16, bool) {
        if let Some(state) = self.pressure_states.get(&cgroup_id) {
            if state.throttled == 1 {
                self.total_packets_throttled += 1;
                return (TCP_WINDOW_FREEZE, true); // Rewritten to 0
            }
        }

        (original_window, false) // Untouched
    }

    pub fn get_metrics(&self) -> EngineMetrics {
        let active_throttled = self
            .pressure_states
            .values()
            .filter(|s| s.throttled == 1)
            .count();

        EngineMetrics {
            total_direct_reclaims: self.total_direct_reclaims,
            total_oom_kills_prevented: self.total_oom_kills_prevented,
            total_packets_throttled: self.total_packets_throttled,
            active_throttled_containers: active_throttled,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_initial_state_normal() {
        let engine = OomShieldEngine::new();
        assert!(engine.is_monitored(RECOMMEND_CGROUP_ID));
        let metrics = engine.get_metrics();
        assert_eq!(metrics.active_throttled_containers, 0);
    }

    #[test]
    fn test_direct_reclaim_freezes_tcp_window() {
        let mut engine = OomShieldEngine::new();

        // 1. Enter direct reclaim under heavy PyTorch batch
        let (status, window) = engine.handle_direct_reclaim_begin(RECOMMEND_CGROUP_ID, 4510, "python3");
        assert_eq!(status, BackpressureStatus::ThrottledZeroWindow);
        assert_eq!(window, 0);

        // 2. Outgoing TCP packet has its window size rewritten to 0
        let (out_window, throttled) = engine.intercept_tcp_packet(RECOMMEND_CGROUP_ID, 8084, 52110, 65535);
        assert_eq!(out_window, 0);
        assert!(throttled);

        // 3. Reclaim finishes -> window restored
        let (status_end, window_end) = engine.handle_direct_reclaim_end(RECOMMEND_CGROUP_ID, 4510, "python3");
        assert_eq!(status_end, BackpressureStatus::Normal);
        assert_eq!(window_end, 65535);

        // 4. Subsequent packets pass with standard window
        let (out_window_normal, throttled_normal) = engine.intercept_tcp_packet(RECOMMEND_CGROUP_ID, 8084, 52110, 65535);
        assert_eq!(out_window_normal, 65535);
        assert!(!throttled_normal);

        let metrics = engine.get_metrics();
        assert_eq!(metrics.total_oom_kills_prevented, 1);
        assert_eq!(metrics.total_packets_throttled, 1);
    }

    #[test]
    fn test_unmonitored_cgroup_bypass() {
        let mut engine = OomShieldEngine::new();
        let unmonitored_cgroup = 0x9999_9999;

        let (status, window) = engine.handle_direct_reclaim_begin(unmonitored_cgroup, 1200, "random-app");
        assert_eq!(status, BackpressureStatus::Normal);
        assert_eq!(window, 65535);

        let (out_window, throttled) = engine.intercept_tcp_packet(unmonitored_cgroup, 80, 443, 65535);
        assert_eq!(out_window, 65535);
        assert!(!throttled);
    }

    #[test]
    fn test_dynamic_registration_and_unregistration() {
        let mut engine = OomShieldEngine::new();
        let qdrant_cgroup = 0x6334_0001;

        assert!(!engine.is_monitored(qdrant_cgroup));
        engine.register_service(qdrant_cgroup, "qdrant-vector-db", 6334);
        assert!(engine.is_monitored(qdrant_cgroup));

        let (status, window) = engine.handle_direct_reclaim_begin(qdrant_cgroup, 9001, "qdrant");
        assert_eq!(status, BackpressureStatus::ThrottledZeroWindow);
        assert_eq!(window, 0);

        engine.unregister_service(qdrant_cgroup);
        assert!(!engine.is_monitored(qdrant_cgroup));
    }
}
