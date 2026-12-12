#!/usr/bin/env bash

# Derived from Community Scripts' Immich Power Tools addon.
# Copyright (c) 2021-2026 community-scripts ORG
# Author: MickLesk (CanbiZ)
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://github.com/immich-power-tools/immich-power-tools

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

MEM_MB=$(awk '/MemTotal/ {printf "%.0f", $2/1024}' /proc/meminfo)
if ((MEM_MB < 4096)); then
  msg_error "At least 4096 MB RAM is required to build Immich Power Tools."
  exit 1
fi

NODE_VERSION="24" NODE_MODULE="bun" setup_nodejs
fetch_and_deploy_gh_release "immich-tools" "immich-power-tools/immich-power-tools" "tarball"

msg_info "Building Immich Power Tools"
cd /opt/immich-tools || exit 1
$STD bun install --frozen-lockfile
VERSION="$(cat ~/.immich-tools)" NEXT_TELEMETRY_DISABLED=1 $STD npm run build
cp -r public .next/standalone/
cp -r .next/static .next/standalone/.next/
mkdir -p .next/standalone/src/db
cp -r src/db/migrations .next/standalone/src/db/
cp -r node_modules/@libsql node_modules/libsql .next/standalone/node_modules/
rm -rf node_modules .next/cache
$STD bun pm cache rm
msg_ok "Built Immich Power Tools"

msg_info "Configuring Immich Power Tools"
get_lxc_ip
useradd --system --user-group --no-create-home --home-dir /opt/immich-tools_data --shell /usr/sbin/nologin immich-tools
mkdir -p /opt/immich-tools_data
chown immich-tools:immich-tools /opt/immich-tools_data
chown -R immich-tools:immich-tools /opt/immich-tools/.next/standalone

cat <<EOF >/opt/immich-tools_data/.env
NODE_ENV=production
NEXT_TELEMETRY_DISABLED=1
PORT=8001
HOSTNAME=0.0.0.0
APP_DB_PATH=/opt/immich-tools_data/app.db

# Configure the existing Immich instance before logging in.
IMMICH_URL=
EXTERNAL_IMMICH_URL=
IMMICH_API_KEY=

DB_HOST=
DB_PORT=5432
DB_USERNAME=
DB_PASSWORD=
DB_DATABASE_NAME=immich

SECURE_COOKIE=false
JWT_SECRET=$(openssl rand -hex 32)
POWER_TOOLS_ENDPOINT_URL=http://${LOCAL_IP}:8001
EOF
chmod 600 /opt/immich-tools_data/.env

cat <<EOF >/etc/systemd/system/immich-tools.service
[Unit]
Description=Immich Power Tools
After=network.target

[Service]
Type=simple
User=immich-tools
WorkingDirectory=/opt/immich-tools/.next/standalone
EnvironmentFile=/opt/immich-tools_data/.env
ExecStart=/usr/bin/node /opt/immich-tools/.next/standalone/server.js
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
systemctl enable -q --now immich-tools
msg_ok "Configured Immich Power Tools"

motd_ssh
customize
cleanup_lxc
