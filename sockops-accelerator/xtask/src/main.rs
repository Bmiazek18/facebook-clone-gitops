use anyhow::Result;
use clap::Parser;
use std::process::Command;

#[derive(Debug, Parser)]
pub struct Options {
    #[clap(subcommand)]
    command: SubCommand,
}

#[derive(Debug, Parser)]
enum SubCommand {
    BuildEbpf(BuildEbpf),
}

#[derive(Debug, Parser)]
pub struct BuildEbpf {
    #[clap(long)]
    release: bool,
}

fn main() -> Result<()> {
    let opts = Options::parse();

    match opts.command {
        SubCommand::BuildEbpf(opts) => build_ebpf(opts),
    }
}

fn build_ebpf(opts: BuildEbpf) -> Result<()> {
    println!("⚙️  Compiling sockops-accelerator-ebpf for Linux Kernel BPF target (bpfel-unknown-none)...");

    let mut cmd = Command::new("cargo");
    cmd.current_dir("sockops-accelerator-ebpf")
        .args(["build", "--target", "bpfel-unknown-none", "-Z", "build-std=core"]);

    if opts.release {
        cmd.arg("--release");
    }

    let status = cmd.status()?;
    if !status.success() {
        anyhow::bail!("Failed to compile eBPF sockops bytecode via bpf-linker");
    }

    println!("✅ BPF sockops bytecode compiled successfully!");
    Ok(())
}
