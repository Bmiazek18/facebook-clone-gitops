use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum BackpressureStatus {
    Normal,
    Warning,
    ThrottledZeroWindow,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FormattedPressureAlert {
    pub timestamp: String,
    pub cgroup_id: u64,
    pub pid: u32,
    pub comm: String,
    pub service_name: String,
    pub pressure_level: String,
    pub action: String,
    pub tcp_window_override: u16,
    pub latency_us: f64,
    pub oom_kill_prevented: bool,
}

impl FormattedPressureAlert {
    pub fn new(
        cgroup_id: u64,
        pid: u32,
        comm: &str,
        service_name: &str,
        pressure_level: &str,
        action: &str,
        tcp_window_override: u16,
        latency_us: f64,
        oom_kill_prevented: bool,
    ) -> Self {
        let now: DateTime<Utc> = Utc::now();
        Self {
            timestamp: now.to_rfc3339(),
            cgroup_id,
            pid,
            comm: comm.to_string(),
            service_name: service_name.to_string(),
            pressure_level: pressure_level.to_string(),
            action: action.to_string(),
            tcp_window_override,
            latency_us,
            oom_kill_prevented,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_formatted_alert_serialization() {
        let alert = FormattedPressureAlert::new(
            0x5a1d_0001,
            8812,
            "python3",
            "recommend-service",
            "Critical",
            "TCP Window Size set to 0 (Zero-Window Freeze)",
            0,
            2.15,
            true,
        );
        let serialized = serde_json::to_string(&alert).unwrap();
        assert!(serialized.contains("recommend-service"));
        assert!(serialized.contains("Zero-Window Freeze"));
    }
}
