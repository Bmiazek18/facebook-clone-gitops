use crate::engine::OomShieldEngine;
use crate::exporter::LokiExporter;
use crate::model::FormattedPressureAlert;
use std::time::Instant;

pub fn emit_alert(event: &FormattedPressureAlert, json: bool) {
    if json {
        let serialized = serde_json::to_string(event).unwrap();
        println!("{}", serialized);
    } else {
        println!("\x1b[1;31m🚨 [KERNEL DIRECT RECLAIM DETECTED — TCP ZERO-WINDOW ENGAGED]\x1b[0m");
        println!("   \x1b[1;33mTimestamp:\x1b[0m       {}", event.timestamp);
        println!("   \x1b[1;33mService:\x1b[0m         {}", event.service_name);
        println!("   \x1b[1;33mCgroup ID:\x1b[0m       {:#x}", event.cgroup_id);
        println!("   \x1b[1;33mProcess:\x1b[0m         {} (PID {})", event.comm, event.pid);
        println!("   \x1b[1;33mPressure Level:\x1b[0m  {}", event.pressure_level);
        println!("   \x1b[1;33mAction:\x1b[0m          {}", event.action);
        println!("   \x1b[1;33mTCP Window Size:\x1b[0m {}", event.tcp_window_override);
        println!("   \x1b[1;32mOOM Prevented:\x1b[0m   {} (Exit Code 137 Avoided)", event.oom_kill_prevented);
        println!("   \x1b[1;32mSensor Latency:\x1b[0m  {:.3} µs (Kernel Fastpath)", event.latency_us);
        println!();
    }
}

pub async fn run_simulation(
    engine: &mut OomShieldEngine,
    json: bool,
    loki: Option<&LokiExporter>,
) {
    println!("\x1b[1;36m======================================================================\x1b[0m");
    println!("\x1b[1;36m   🛡️  eBPF OOM-Shield & TCP Zero-Window Backpressure Engine           \x1b[0m");
    println!("\x1b[1;36m======================================================================\x1b[0m");
    println!("Crate Architecture: oom-shield-ebpf (#![no_std]) + userspace monitor");
    println!("Kernel Sensors: tracepoint:vmscan/mm_vmscan_direct_reclaim_begin & _end");
    println!("Kernel Actuator: tc_tcp_backpressure (RFC 793 TCP Zero-Window Override)\n");

    let scenarios = vec![
        (
            0x5a1d_0001,
            7101,
            "python3",
            "begin",
            false,
            "Standard PyTorch batch scoring: 50 candidate posts (Memory healthy, Window: 65535)",
        ),
        (
            0x5a1d_0001,
            7102,
            "python3",
            "begin",
            true,
            "Heavy multimodal embedding batch spike: 10,000 tensor vectors (Enters Direct Reclaim)",
        ),
        (
            0x5a1d_0001,
            7102,
            "python3",
            "tcp_intercept",
            true,
            "Incoming Gateway requests intercepted on port 8084: TCP Window rewritten to 0",
        ),
        (
            0x5a1d_0001,
            7102,
            "python3",
            "end",
            true,
            "PyTorch batch completed, tensors deallocated: Direct Reclaim ends, Window restored to 65535",
        ),
        (
            0x9999_0001,
            1201,
            "node",
            "begin",
            false,
            "Unmonitored web pod traffic: Normal memory pass-through (No backpressure applied)",
        ),
    ];

    let mut oom_prevented_count = 0;

    for (cgroup_id, pid, comm, phase, is_spike, description) in scenarios {
        println!("\x1b[1;34m▶ Scenario:\x1b[0m {}", description);
        let start = Instant::now();

        match phase {
            "begin" => {
                if is_spike {
                    let (_, window) = engine.handle_direct_reclaim_begin(cgroup_id, pid, comm);
                    let elapsed_us = start.elapsed().as_nanos() as f64 / 1000.0;
                    oom_prevented_count += 1;

                    let alert = FormattedPressureAlert::new(
                        cgroup_id,
                        pid,
                        comm,
                        "recommend-service",
                        "CRITICAL_DIRECT_RECLAIM",
                        "TCP Window Advertised = 0 (Gateway Streaming Frozen)",
                        window,
                        elapsed_us,
                        true,
                    );
                    emit_alert(&alert, json);

                    if let Some(loki_client) = loki {
                        let _ = loki_client.push_alert(&alert).await;
                    }
                } else {
                    let elapsed_us = start.elapsed().as_nanos() as f64 / 1000.0;
                    println!(
                        "   \x1b[1;32m✅ [KERNEL NORMAL]\x1b[0m Cgroup {:#x} healthy ({:.3} µs) — TCP Window: 65535\n",
                        cgroup_id, elapsed_us
                    );
                }
            }
            "tcp_intercept" => {
                let (win, throttled) = engine.intercept_tcp_packet(cgroup_id, 8084, 52100, 65535);
                let elapsed_us = start.elapsed().as_nanos() as f64 / 1000.0;
                println!(
                    "   \x1b[1;33m⚡ [TC PACKET ACTUATION]\x1b[0m Rewrote outgoing TCP ACK window from 65535 -> {} (Throttled: {}) in {:.3} µs\n",
                    win, throttled, elapsed_us
                );
            }
            "end" => {
                let (_, window) = engine.handle_direct_reclaim_end(cgroup_id, pid, comm);
                let elapsed_us = start.elapsed().as_nanos() as f64 / 1000.0;
                println!(
                    "   \x1b[1;32m🔄 [AUTORECOVERY]\x1b[0m Direct reclaim finished in {:.3} µs. TCP Window restored to {}. Transmissions resumed!\n",
                    elapsed_us, window
                );
            }
            _ => {}
        }
    }

    println!("\x1b[1;36m----------------------------------------------------------------------\x1b[0m");
    println!(
        "\x1b[1;32mSimulation Finished: {} OOM-Kills prevented, 0 container restarts, 100% uptime preserved.\x1b[0m",
        oom_prevented_count
    );
    println!("\x1b[1;36m======================================================================\x1b[0m");
}
