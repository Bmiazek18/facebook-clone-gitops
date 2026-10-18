# ==============================================================================
# Multi-stage Dockerfile for eBPF Sockops TCP Bypass Accelerator (Aya Workspace)
# ==============================================================================

FROM rust:1.80-bullseye AS builder

WORKDIR /build
RUN apt-get update && apt-get install -y clang llvm libelf-dev bpftool linux-headers-generic

COPY Cargo.toml Cargo.lock ./
COPY sockops-accelerator-common ./sockops-accelerator-common
COPY sockops-accelerator-ebpf ./sockops-accelerator-ebpf
COPY sockops-accelerator ./sockops-accelerator
COPY xtask ./xtask

RUN cargo build --release -p sockops-accelerator

# Final runtime image
FROM debian:bullseye-slim

RUN apt-get update && apt-get install -y ca-certificates && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=builder /build/target/release/sockops-accelerator /app/sockops-accelerator

ENTRYPOINT ["/app/sockops-accelerator", "--daemon"]
