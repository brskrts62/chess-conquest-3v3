FROM debian:bookworm-slim

ARG GODOT_VERSION=4.7.2-stable

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    unzip \
    libfontconfig1 \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" -o /tmp/godot.zip \
    && unzip -q /tmp/godot.zip -d /tmp/godot_bin \
    && mv "/tmp/godot_bin/Godot_v${GODOT_VERSION}_linux.x86_64" /usr/local/bin/godot \
    && chmod +x /usr/local/bin/godot \
    && rm -rf /tmp/godot.zip /tmp/godot_bin

WORKDIR /app

COPY . /app

RUN godot --headless --path . --import

ENV PORT=8765
ENV ROOM_CODE=TEST
ENV LOCALE=tr

EXPOSE 8765

CMD ["sh", "-c", "exec godot --headless --path . -- --server --port=${PORT:-8765} --room=${ROOM_CODE:-TEST} --locale=${LOCALE:-tr}"]
