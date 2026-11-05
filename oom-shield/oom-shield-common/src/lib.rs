#![no_std]

#[cfg(feature = "user")]
extern crate alloc;

#[cfg(feature = "user")]
use serde::{Deserialize, Serialize};

/// Target machine learning and inference service ports for TCP backpressure
pub const RECOMMEND_SERVICE_PORT: u16 = 8084;
pub const QDRANT_GRPC_PORT: u16 = 6334;
pub const INFERENCE_SERVICE_PORT: u16 = 8088;

/// Default container cgroup identifier for recommend-service
pub const RECOMMEND_CGROUP_ID: u64 = 0x5a1d_0001;

/// Standard TCP window size vs frozen zero-window for backpressure
pub const TCP_WINDOW_DEFAULT: u16 = 65535;
pub const TCP_WINDOW_FREEZE: u16 = 0;

/// Pressure classification level for Linux memory subsystem
#[repr(u8)]
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[cfg_attr(feature = "user", derive(Serialize, Deserialize))]
pub enum PressureLevel {
    Normal = 0,
    Warning = 1,
    Critical = 2,
}

impl Default for PressureLevel {
    fn default() -> Self {
        Self::Normal
    }
}

/// Real-time state stored in BPF Map: BPF_MAP_TYPE_HASH per monitored Cgroup
#[repr(C)]
#[derive(Clone, Copy, Debug, Default)]
#[cfg_attr(feature = "user", derive(Serialize, Deserialize))]
pub struct CgroupPressureState {
    pub cgroup_id: u64,
    pub throttled: u32,
    pub direct_reclaim_count: u64,
    pub last_reclaim_start_ns: u64,
    pub last_reclaim_duration_ns: u64,
    pub target_window_size: u16,
    pub pad: [u8; 6],
}

/// Security and backpressure telemetry event streamed to userspace via RingBuf
#[repr(C)]
#[derive(Clone, Copy, Debug)]
#[cfg_attr(feature = "user", derive(Serialize, Deserialize))]
pub struct MemoryPressureEvent {
    pub timestamp_ns: u64,
    pub cgroup_id: u64,
    pub pid: u32,
    pub reclaim_order: u32,
    pub pressure_level: u8,
    pub throttled: u8,
    pub window_override: u16,
    pub comm: [u8; 16],
    pub service_name: [u8; 32],
}

impl Default for MemoryPressureEvent {
    fn default() -> Self {
        Self {
            timestamp_ns: 0,
            cgroup_id: 0,
            pid: 0,
            reclaim_order: 0,
            pressure_level: PressureLevel::Normal as u8,
            throttled: 0,
            window_override: TCP_WINDOW_DEFAULT,
            comm: [0; 16],
            service_name: [0; 32],
        }
    }
}
