#!/usr/bin/env bash
_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")
# Copyright (c) 2021-2026 community-scripts ORG
# Author: Hannes Logeke (hanlog-4)
# License: MIT | https://github.com/community-scripts/ProxmoxVED/raw/main/LICENSE
# Source: https://git.zx2c4.com/cgit/

APP="cgit"
var_tags="${var_tags:-git;repository;devtools}"
var_cpu="${var_cpu:-1}"
var_ram="${var_ram:-512}"
var_disk="${var_disk:-2}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
#var_arm64="${var_arm64:-no}" # unset = ask the user; set yes/no only when verified
var_unprivileged="${var_unprivileged:-1}"

export var_git_sync="${var_git_sync:-}"
export var_github_token="${var_github_token:-}"
export var_gitlab_token="${var_gitlab_token:-}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -f /usr/lib/cgit/cgit.cgi ]]; then
    msg_error "No ${APP} Installation Found!"
    exit
  fi

  msg_info "Updating ${APP}"
  $STD apt update
  if [[ -f /etc/cron.daily/git-sync ]]; then
    $STD apt install -y cgit cron fcgiwrap git jq nginx
  else
    $STD apt install -y cgit fcgiwrap git nginx
  fi
  msg_ok "Updated ${APP}"

  msg_info "Restarting Services"
  systemctl restart nginx fcgiwrap
  msg_ok "Restarted Services"
  msg_ok "Updated successfully!"
  exit
}

start
build_container
description

msg_ok "Completed Successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}http://${IP}${CL}"
echo -e "${INFO}${YW}Place bare git repositories in:${CL}"
echo -e "${TAB}${BGN}/var/lib/git${CL}"
if [[ "${var_git_sync,,}" =~ ^(y|yes)$ ]]; then
  echo -e "${INFO}${YW}Automated GitHub/GitLab mirrors run daily; tokens live in:${CL}"
  echo -e "${TAB}${BGN}/etc/git-sync.conf${CL}"
fi
