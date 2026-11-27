# Kitchen Clash duel server (headless Godot). Listens on $PORT (Render sets it).
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends wget unzip ca-certificates libfontconfig1 \
 && rm -rf /var/lib/apt/lists/*
RUN wget -q https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip \
 && unzip -q Godot_v4.3-stable_linux.x86_64.zip && mv Godot_v4.3-stable_linux.x86_64 /usr/local/bin/godot \
 && rm Godot_v4.3-stable_linux.x86_64.zip
WORKDIR /app
COPY . /app
RUN godot --headless --path /app --editor --quit || true
ENV PORT=9080
EXPOSE 9080
CMD ["sh", "-c", "godot --headless --path /app res://server/server.tscn -- --port ${PORT}"]
