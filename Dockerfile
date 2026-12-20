# MoE4All (https://github.com/Headmaster218/MoE4All) container image.
#
# Build:  docker build -t moe4all:latest .
# Run:    docker run --rm --device /dev/dri --group-add video -p 11434:8080 \
#           -v moe4all-models:/models moe4all:latest \
#           serve unsloth/Qwen4-35B-A3B-GGUF:UD-IQ4_XS --addr 0.0.0.0:8080

FROM ubuntu:26.04 AS builder

ENV DEBIAN_FRONTEND=noninteractive \
    RUSTUP_HOME=/usr/local/rustup \
    CARGO_HOME=/usr/local/cargo \
    PATH=/usr/local/cargo/bin:${PATH}

# Ubuntu 26.04 ships shaderc/glslc 2026.x. The Vulkan compute shaders require
# shaderc >= 2025 (Ubuntu 24.04's 2023.8 fails the dp4a shader build).
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential \
        ca-certificates \
        curl \
        glslc \
        pkg-config \
    && rm -rf /var/lib/apt/lists/*

# rust-toolchain.toml pins 1.97.1; install the same toolchain up front.
RUN curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
    | sh -s -- -y --no-modify-path --profile minimal \
        --default-toolchain 1.97.1 -c rustfmt -c clippy

WORKDIR /src
COPY . .

RUN cargo build --release --locked -p infr-cli

FROM ubuntu:26.04 AS runtime

ENV DEBIAN_FRONTEND=noninteractive \
    HF_HUB_CACHE=/models

# Vulkan loader + Mesa RADV userspace driver; the host only passes /dev/dri
# through. curl is used by the compose healthcheck.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        libvulkan1 \
        mesa-vulkan-drivers \
    && rm -rf /var/lib/apt/lists/*

COPY --from=builder /src/target/release/infr /usr/local/bin/infr
RUN ldd /usr/local/bin/infr > /tmp/ldd.txt \
    && ! grep -q "not found" /tmp/ldd.txt \
    && rm /tmp/ldd.txt

EXPOSE 8080
ENTRYPOINT ["infr"]
CMD ["--help"]
