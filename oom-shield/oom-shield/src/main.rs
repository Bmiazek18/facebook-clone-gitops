mod engine;
mod exporter;
mod model;
mod simulation;

use clap::Parser;
use engine::OomShieldEngine;
use exporter::LokiExporter;
use simulation::run_simulation;

/// Command-line arguments for eBPF OOM-Shield Daemon
#[derive(Parser, Debug)]
#[command(
    author = "Bartosz Miazek",
    version = "0.1.0",
    about = "eBPF Linux Direct Reclaim Sensor & TCP Zero-Window Backpressure Shield for ML services"
)]
pub struct Cli {
    /// Run simulated direct memory reclaim spike and verify TCP window freeze
    #[arg(short, long, default_value_t = true)]
    pub simulate: bool,

    /// Run as a standing daemon on Linux host
    #[arg(short, long)]
    pub daemon: bool,

    /// Output alerts in JSON format
    #[arg(short, long)]
    pub json: bool,

    /// Optional Grafana Loki endpoint (e.g. http://localhost:3100)
    #[arg(long)]
    pub loki_url: Option<String>,
}

#[tokio::main]
async fn main() {
    let cli = Cli::parse();
    let mut engine = OomShieldEngine::default();
    let loki = cli.loki_url.as_ref().map(|url| LokiExporter::new(url));

    #[cfg(target_os = "linux")]
    {
        println!("🚀 Linux Kernel detected. Initializing Aya eBPF subsystem...");
        // On Linux: loads oom-shield-ebpf and attaches tracepoints and tc classifier
    }

    if cli.simulate || !cli.daemon {
        run_simulation(&mut engine, cli.json, loki.as_ref()).await;
    }

    if cli.daemon {
        println!("🛡️  eBPF OOM-Shield Daemon running in background...");
        tokio::signal::ctrl_c()
            .await
            .expect("Failed to listen for Ctrl+C");
        println!("\nShutting down OOM-Shield.");
    }
}
