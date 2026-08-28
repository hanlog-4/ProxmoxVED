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

if [[ -z "${var_git_sync:-}" ]]; then
  read -r -p "${TAB3}Would you like to configure automated GitHub/GitLab backups? (y/n): " var_git_sync
fi

if [[ "${var_git_sync,,}" =~ ^(y|yes)$ ]]; then
  if [[ -z "${var_github_token:-}" ]]; then
    read -r -p "${TAB3}GitHub token (leave empty to skip GitHub): " var_github_token
  fi
  if [[ -z "${var_gitlab_token:-}" ]]; then
    read -r -p "${TAB3}GitLab token (leave empty to skip GitLab): " var_gitlab_token
  fi
  if [[ -z "${var_github_token:-}" && -z "${var_gitlab_token:-}" ]]; then
    msg_warn "No tokens provided - git-sync will skip both platforms until /etc/git-sync.conf is filled in."
  fi

  msg_info "Installing Git Sync Dependencies"
  $STD apt install -y cron jq
  msg_ok "Installed Git Sync Dependencies"

  msg_info "Configuring Git Sync"
  cat <<EOF >/etc/git-sync.conf
GITHUB_TOKEN='${var_github_token}'
GITLAB_TOKEN='${var_gitlab_token}'
EOF
  chmod 600 /etc/git-sync.conf

  cat <<'EOF' >/usr/local/bin/git-sync.sh
#!/usr/bin/env bash
# cgit repository mirror (installed by the cgit template).
# Mirrors every repository the configured accounts can access:
#   GitHub -> /var/lib/git/github/<owner>/<repo>.git
#   GitLab -> /var/lib/git/gitlab/<namespace>/<repo>.git
# Tokens are read from /etc/git-sync.conf; leave a token empty to skip that
# platform. Runs daily via /etc/cron.daily/git-sync, or manually:
#   /usr/local/bin/git-sync.sh

set -a
# shellcheck disable=SC1091
source /etc/git-sync.conf 2>/dev/null || true
set +a

GITLAB_HOST="${GITLAB_HOST:-https://gitlab.com}"

mirror_repo() {
  local url="$1" dest="$2" header="$3"
  if [[ -d "${dest}" ]]; then
    git -C "${dest}" -c "http.extraHeader=${header}" remote update --prune
  else
    mkdir -p "$(dirname "${dest}")"
    git -c "http.extraHeader=${header}" clone --mirror "${url}" "${dest}"
  fi
}

sync_github() {
  [[ -z "${GITHUB_TOKEN:-}" ]] && return 0
  local page=1 repos url dest
  while :; do
    repos=$(curl -fsSL -H "Authorization: Bearer ${GITHUB_TOKEN}" \
      "https://api.github.com/user/repos?per_page=100&affiliation=owner,collaborator,organization_member&page=${page}") || {
      echo "GitHub API request failed" >&2
      return 1
    }
    [[ "$(echo "${repos}" | jq -r 'length')" == "0" ]] && break
    while read -r url; do
      dest="/var/lib/git/github/${url#https://github.com/}"
      mirror_repo "${url}" "${dest}" "Authorization: Bearer ${GITHUB_TOKEN}" ||
        echo "Failed to mirror ${url}" >&2
    done < <(echo "${repos}" | jq -r '.[].clone_url')
    page=$((page + 1))
  done
}

sync_gitlab() {
  [[ -z "${GITLAB_TOKEN:-}" ]] && return 0
  local page=1 repos url dest
  while :; do
    repos=$(curl -fsSL -H "PRIVATE-TOKEN: ${GITLAB_TOKEN}" \
      "${GITLAB_HOST}/api/v4/projects?membership=true&per_page=100&page=${page}") || {
      echo "GitLab API request failed" >&2
      return 1
    }
    [[ "$(echo "${repos}" | jq -r 'length')" == "0" ]] && break
    while read -r url; do
      dest="/var/lib/git/gitlab/${url#"${GITLAB_HOST}"/}"
      mirror_repo "${url}" "${dest}" "PRIVATE-TOKEN: ${GITLAB_TOKEN}" ||
        echo "Failed to mirror ${url}" >&2
    done < <(echo "${repos}" | jq -r '.[].http_url_to_repo')
    page=$((page + 1))
  done
}

sync_github
sync_gitlab
EOF
  chmod +x /usr/local/bin/git-sync.sh

  cat <<'EOF' >/etc/cron.daily/git-sync
#!/usr/bin/env bash
/usr/local/bin/git-sync.sh
EOF
  chmod +x /etc/cron.daily/git-sync
  msg_ok "Configured Git Sync"
fi

motd_ssh
customize
cleanup_lxc
