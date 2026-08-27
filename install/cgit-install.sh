#!/usr/bin/env bash

# Copyright (c) 2021-2026 community-scripts ORG
# Author: Hannes Logeke (hanlog-4)
# License: MIT | https://github.com/community-scripts/ProxmoxVED/raw/main/LICENSE
# Source: https://git.zx2c4.com/cgit/

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"
color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

msg_info "Installing Dependencies"
$STD apt install -y \
  cgit \
  fcgiwrap \
  git \
  nginx
msg_ok "Installed Dependencies"

msg_info "Setting up Repository Directory"
mkdir -p /var/lib/git
chown -R www-data:www-data /var/lib/git
msg_ok "Set up Repository Directory"

msg_info "Configuring cgit"
cat <<EOF >/etc/cgitrc
css=/cgit.css
logo=/cgit.png
favicon=/favicon.ico
scan-path=/var/lib/git
EOF
msg_ok "Configured cgit"

msg_info "Configuring Nginx"
cat <<'EOF' >/etc/nginx/sites-available/cgit
server {
  listen 80 default_server;
  server_name _;

  root /usr/share/cgit;

  location / {
    try_files $uri @cgit;
  }

  location @cgit {
    include /etc/nginx/fastcgi_params;
    fastcgi_param SCRIPT_FILENAME /usr/lib/cgit/cgit.cgi;
    fastcgi_param PATH_INFO $uri;
    fastcgi_param QUERY_STRING $args;
    fastcgi_pass unix:/run/fcgiwrap.socket;
  }
}
EOF
ln -sf /etc/nginx/sites-available/cgit /etc/nginx/sites-enabled/cgit
rm -f /etc/nginx/sites-enabled/default
$STD nginx -t
systemctl enable -q --now fcgiwrap
systemctl enable -q --now nginx
systemctl reload nginx
msg_ok "Configured Nginx"

motd_ssh
customize
cleanup_lxc
