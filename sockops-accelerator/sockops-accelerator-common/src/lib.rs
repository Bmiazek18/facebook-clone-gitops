#![no_std]

#[cfg(feature = "user")]
extern crate alloc;

#[cfg(feature = "user")]
use serde::{Deserialize, Serialize};

/// Target services and ports for zero-copy TCP socket bypass
pub const REDIS_PORT: u32 = 6379;
pub const CHAT_SERVICE_WS_PORT: u32 = 8085;
pub const CHAT_SERVICE_GRPC_PORT: u32 = 9090;

/// IPv4 loopback address (127.0.0.1 in network byte order: 0x0100007F, host: 0x7F000001)
pub const IPV4_LOOPBACK: u32 = 0x7F000001;
pub const AF_INET: u32 = 2;

/// 4-Tuple socket identifier used as key in BPF_MAP_TYPE_SOCKHASH
#[repr(C)]
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord, Default)]
#[cfg_attr(feature = "user", derive(Serialize, Deserialize))]
pub struct SockKey {
    pub src_ip: u32,
    pub dst_ip: u32,
    pub src_port: u32,
    pub dst_port: u32,
    pub family: u32,
}

impl SockKey {
    pub const fn new(src_ip: u32, dst_ip: u32, src_port: u32, dst_port: u32) -> Self {
        Self {
            src_ip,
            dst_ip,
            src_port,
            dst_port,
            family: AF_INET,
        }
    }

    /// Return the symmetric reverse key for peer socket lookup in SOCKHASH
    pub const fn reverse(&self) -> Self {
        Self {
            src_ip: self.dst_ip,
            dst_ip: self.src_ip,
            src_port: self.dst_port,
            dst_port: self.src_port,
            family: self.family,
        }
    }

    /// Check if connection is collocated on the same node (loopback or same IP)
    pub fn is_collocated(&self) -> bool {
        self.src_ip == self.dst_ip
            || self.src_ip == IPV4_LOOPBACK
            || self.dst_ip == IPV4_LOOPBACK
    }

    /// Check if socket involves chat-service and Redis/WebSocket communication
    pub fn is_target_service(&self) -> bool {
        let is_redis = self.src_port == REDIS_PORT || self.dst_port == REDIS_PORT;
        let is_chat = self.src_port == CHAT_SERVICE_WS_PORT
            || self.dst_port == CHAT_SERVICE_WS_PORT
            || self.src_port == CHAT_SERVICE_GRPC_PORT
            || self.dst_port == CHAT_SERVICE_GRPC_PORT;

        is_redis || is_chat
    }
}

/// Statistics and telemetry emitted when packets bypass the TCP/IP stack
#[repr(C)]
#[derive(Clone, Copy, Debug, Default)]
#[cfg_attr(feature = "user", derive(Serialize, Deserialize))]
pub struct AccelerationEvent {
    pub timestamp_ns: u64,
    pub key: SockKey,
    pub bytes_redirected: u64,
    pub packets_redirected: u64,
    pub latency_us_std: f64,
    pub latency_us_bpf: f64,
}

impl AccelerationEvent {
    pub fn latency_reduction_pct(&self) -> f64 {
        if self.latency_us_std <= 0.0 {
            return 0.0;
        }
        let diff = self.latency_us_std - self.latency_us_bpf;
        (diff / self.latency_us_std) * 100.0
    }
}
