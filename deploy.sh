#!/bin/bash
# ============================================================
#  免费 Gemini API + New-API + 聊天界面 一键部署
#  功能: 自动注册 Gemini 账号 → 接入 New-API → 部署聊天界面
# ============================================================

set -euo pipefail

SCRIPT_VERSION="1.0"
LOG_FILE="/var/log/gemini-newapi-chat.log"
INSTALL_DIR="/opt/gemini-newapi-chat"

# New-API 配置
NEWAPI_URL="${NEWAPI_URL:-http://localhost:3000}"
NEWAPI_TOKEN="${NEWAPI_TOKEN:-}"

# Gemini Business2API 配置
GEMINI_B2API_URL="${GEMINI_B2API_URL:-http://localhost:7860}"
GEMINI_ADMIN_KEY="${GEMINI_ADMIN_KEY:-}"

# 聊天界面配置
CHAT_UI_PORT="${CHAT_UI_PORT:-3001}"
CHAT_UI_PASSWD="${CHAT_UI_PASSWD:-}"

# 颜色
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'

_log() {
    local level="$1" icon="$2" msg="$3"
    local ts; ts=$(date '+%H:%M:%S')
    local color="${NC}"
    case "$level" in
        INFO)  color="${GREEN}" ;;
        WARN)  color="${YELLOW}" ;;
        ERROR) color="${RED}" ;;
        STEP)  color="${CYAN}" ;;
    esac
    echo -e "${color}[${ts}] ${icon} ${msg}${NC}"
    echo "[${ts}] [${level}] ${msg}" >> "${LOG_FILE}" 2>/dev/null || true
}

log_info()  { _log INFO  "✓" "$1"; }
log_warn()  { _log WARN  "⚠" "$1"; }
log_error() { _log ERROR "✗" "$1"; }
log_step()  { _log STEP  "→" "$1"; }

die() { log_error "$1"; exit 1; }

# ─────────────────────── 参数解析 ───────────────────────

usage() {
    cat << EOF
用法: sudo bash deploy.sh [命令] [选项]

命令:
  all              部署全部（Gemini + New-API渠道 + 聊天界面）
  register         只注册 Gemini 账号并接入 New-API
  channel          只创建 New-API 渠道
  chatui           只部署聊天界面

选项:
  --newapi-url URL      New-API 地址 (默认: http://localhost:3000)
  --newapi-token TOKEN  New-API 管理员密钥
  --gemini-url URL      Gemini B2API 地址 (默认: http://localhost:7860)
  --gemini-key KEY      Gemini B2API 管理员密钥
  --chat-port PORT      聊天界面端口 (默认: 3001)
  --chat-passwd PASS    聊天界面访问密码
  -h, --help            显示帮助

示例:
  sudo bash deploy.sh all --newapi-token sk-xxxx --gemini-key xxxx
EOF
    exit 0
}

# ─────────────────────── 工具函数 ───────────────────────

retry() {
    local max=$1 delay=$2 desc="$3"; shift 3
    local attempt=1
    while [ $attempt -le $max ]; do
        if "$@" >> "${LOG_FILE}" 2>&1; then return 0; fi
        log_warn "${desc}: 第 ${attempt}/${max} 次失败，${delay}s 后重试..."
        sleep "$delay"; attempt=$((attempt + 1))
    done
    return 1
}

# ─────────────────────── 注册 Gemini 账号 ───────────────────────

register_gemini_accounts() {
    log_step "注册 Gemini 账号..."
    
    if [ -z "$GEMINI_ADMIN_KEY" ]; then
        die "缺少 Gemini B2API 管理员密钥，请使用 --gemini-key 指定"
    fi

    # 检查 gemini-business2api 是否运行
    if ! curl -sf "${GEMINI_B2API_URL}/" >/dev/null 2>&1; then
        die "Gemini B2API 未运行: ${GEMINI_B2API_URL}"
    fi

    log_info "Gemini B2API 连接正常"
    
    # 调用注册 API（这里需要 gemini-business2api 支持批量注册）
    # 如果不支持，使用 selenium 自动注册
    
    log_info "开始自动注册 Gemini 账号..."
    
    # 创建自动注册脚本
    mkdir -p "${INSTALL_DIR}"
    cat > "${INSTALL_DIR}/auto_register.py" << 'PYEOF'
#!/usr/bin/env python3
"""
Gemini 账号自动注册脚本
使用临时邮箱自动注册 Gemini 账号
"""

import requests
import json
import time
import random
import string
import argparse
from typing import Optional, List

class DuckMailClient:
    """DuckMail 临时邮箱客户端"""
    
    def __init__(self):
        self.session = requests.Session()
        self.domain = "duckmail.sbs"
        self.email = None
        self.token = None
        
    def generate_email(self) -> str:
        """生成随机邮箱"""
        username = ''.join(random.choices(string.ascii_lowercase + string.digits, k=10))
        self.email = f"{username}@{self.domain}"
        return self.email
    
    def get_messages(self) -> List[dict]:
        """获取邮件列表"""
        try:
            resp = self.session.get(
                f"https://api.duckmail.sbs/mailbox/{self.email}",
                timeout=30
            )
            return resp.json().get("messages", [])
        except Exception as e:
            print(f"获取邮件失败: {e}")
            return []
    
    def get_message_content(self, message_id: str) -> str:
        """获取邮件内容"""
        try:
            resp = self.session.get(
                f"https://api.duckmail.sbs/message/{message_id}",
                timeout=30
            )
            return resp.json().get("content", "")
        except Exception as e:
            print(f"获取邮件内容失败: {e}")
            return ""

class GeminiAutoRegister:
    """Gemini 自动注册"""
    
    def __init__(self, b2api_url: str, admin_key: str, proxy: Optional[str] = None):
        self.b2api_url = b2api_url.rstrip('/')
        self.admin_key = admin_key
        self.proxy = proxy
        self.session = requests.Session()
        if proxy:
            self.session.proxies = {
                'http': proxy,
                'https': proxy
            }
    
    def register_account(self, mail_client: DuckMailClient) -> Optional[dict]:
        """注册单个账号"""
        try:
            # 调用 gemini-business2api 的注册 API
            # 这里假设 b2api 提供了注册接口
            resp = self.session.post(
                f"{self.b2api_url}/admin/register",
                headers={"Authorization": f"Bearer {self.admin_key}"},
                json={
                    "email": mail_client.email,
                    "temp_mail_provider": "duckmail"
                },
                timeout=120
            )
            
            if resp.status_code == 200:
                result = resp.json()
                return {
                    "email": mail_client.email,
                    "api_key": result.get("api_key"),
                    "status": "success"
                }
            else:
                print(f"注册失败: {resp.text}")
                return None
                
        except Exception as e:
            print(f"注册异常: {e}")
            return None
    
    def register_batch(self, count: int = 5) -> List[dict]:
        """批量注册账号"""
        accounts = []
        
        for i in range(count):
            print(f"\n[{i+1}/{count}] 开始注册...")
            
            mail = DuckMailClient()
            email = mail.generate_email()
            print(f"  邮箱: {email}")
            
            account = self.register_account(mail)
            if account:
                accounts.append(account)
                print(f"  ✓ 注册成功: {account['api_key'][:20]}...")
            else:
                print(f"  ✗ 注册失败")
            
            # 随机延迟 3-8 秒
            time.sleep(random.randint(3, 8))
        
        return accounts

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--b2api-url", default="http://localhost:7860")
    parser.add_argument("--admin-key", required=True)
    parser.add_argument("--count", type=int, default=5)
    parser.add_argument("--proxy", default=None)
    parser.add_argument("--output", default="/opt/gemini-newapi-chat/accounts.json")
    
    args = parser.parse_args()
    
    print("=" * 50)
    print("Gemini 账号自动注册")
    print("=" * 50)
    
    registrator = GeminiAutoRegister(args.b2api_url, args.admin_key, args.proxy)
    accounts = registrator.register_batch(args.count)
    
    # 保存结果
    import os
    os.makedirs(os.path.dirname(args.output), exist_ok=True)
    with open(args.output, 'w') as f:
        json.dump(accounts, f, indent=2, ensure_ascii=False)
    
    print(f"\n✓ 注册完成: {len(accounts)}/{args.count} 成功")
    print(f"✓ 账号已保存: {args.output}")
    
    return accounts

if __name__ == "__main__":
    main()
PYEOF
    chmod +x "${INSTALL_DIR}/auto_register.py"

    # 安装 Python 依赖
    pip install requests -q 2>/dev/null || true
    
    # 运行注册脚本
    python3 "${INSTALL_DIR}/auto_register.py" \
        --b2api-url "$GEMINI_B2API_URL" \
        --admin-key "$GEMINI_ADMIN_KEY" \
        --count 5 \
        --output "${INSTALL_DIR}/accounts.json" || {
        log_warn "自动注册失败，请确保 gemini-business2api 支持自动注册 API"
        log_info "如需手动注册，请访问: ${GEMINI_B2API_URL}"
    }
}

# ─────────────────────── 创建 New-API 渠道 ───────────────────────

create_newapi_channel() {
    log_step "创建 New-API 渠道..."
    
    if [ -z "$NEWAPI_TOKEN" ]; then
        die "缺少 New-API 管理员密钥，请使用 --newapi-token 指定"
    fi

    # 检查 New-API 是否运行
    if ! curl -sf "${NEWAPI_URL}/api/status" >/dev/null 2>&1 && \
         ! curl -sf "${NEWAPI_URL}/" >/dev/null 2>&1; then
        die "New-API 未运行: ${NEWAPI_URL}"
    fi

    log_info "New-API 连接正常"
    
    # 创建渠道脚本
    cat > "${INSTALL_DIR}/create_channel.py" << 'PYEOF'
#!/usr/bin/env python3
import requests
import json
import sys
import argparse

def create_channel(newapi_url: str, token: str, gemini_url: str, gemini_key: str):
    """创建 Gemini 渠道"""
    
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json"
    }
    
    # 1. 检查是否已存在渠道
    resp = requests.get(f"{newapi_url}/api/channel", headers=headers, timeout=30)
    if resp.status_code == 200:
        channels = resp.json().get("data", [])
        for ch in channels:
            if ch.get("name") == "Gemini API Pool":
                print("渠道 'Gemini API Pool' 已存在，更新配置...")
                channel_id = ch.get("id")
                # 更新渠道
                update_data = {
                    "id": channel_id,
                    "name": "Gemini API Pool",
                    "type": 24,  # Gemini
                    "key": gemini_key,
                    "base_url": gemini_url,
                    "models": [
                        "gemini-2.5-flash",
                        "gemini-2.5-pro",
                        "gemini-3-flash-preview",
                        "gemini-3-pro-preview",
                        "gemini-3.1-pro-preview",
                        "gemini-auto"
                    ],
                    "group": "default",
                    "priority": 0,
                    "weight": 0,
                    "is_edit": True
                }
                resp = requests.put(f"{newapi_url}/api/channel", 
                    headers=headers, json=update_data, timeout=30)
                if resp.status_code == 200:
                    print(f"✓ 渠道已更新 (ID: {channel_id})")
                    return True
                else:
                    print(f"✗ 更新失败: {resp.text}")
                    return False
    
    # 2. 创建新渠道
    channel_data = {
        "name": "Gemini API Pool",
        "type": 24,  # Gemini
        "key": gemini_key,
        "base_url": gemini_url,
        "models": [
            "gemini-2.5-flash",
            "gemini-2.5-pro",
            "gemini-3-flash-preview",
            "gemini-3-pro-preview",
            "gemini-3.1-pro-preview",
            "gemini-auto"
        ],
        "group": "default",
        "priority": 0,
        "weight": 0
    }
    
    resp = requests.post(f"{newapi_url}/api/channel", 
        headers=headers, json=channel_data, timeout=30)
    
    if resp.status_code == 200:
        result = resp.json()
        if result.get("success"):
            print(f"✓ 渠道创建成功 (ID: {result.get('data', {}).get('id')})")
            return True
    
    print(f"✗ 创建失败: {resp.text}")
    return False

def test_channel(newapi_url: str, token: str):
    """测试渠道"""
    print("\n测试渠道...")
    
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json"
    }
    
    test_data = {
        "model": "gemini-2.5-flash",
        "messages": [{"role": "user", "content": "Hello"}],
        "max_tokens": 10
    }
    
    resp = requests.post(f"{newapi_url}/v1/chat/completions",
        headers=headers, json=test_data, timeout=60)
    
    if resp.status_code == 200:
        print("✓ 渠道测试通过")
        return True
    else:
        print(f"✗ 测试失败: {resp.status_code} {resp.text[:200]}")
        return False

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--newapi-url", required=True)
    parser.add_argument("--token", required=True)
    parser.add_argument("--gemini-url", required=True)
    parser.add_argument("--gemini-key", required=True)
    parser.add_argument("--test", action="store_true")
    
    args = parser.parse_args()
    
    print("=" * 50)
    print("New-API 渠道管理")
    print("=" * 50)
    print(f"New-API: {args.newapi_url}")
    print(f"Gemini:  {args.gemini_url}")
    print()
    
    if create_channel(args.newapi_url, args.token, args.gemini_url, args.gemini_key):
        if args.test:
            test_channel(args.newapi_url, args.token)
        print("\n✓ 完成")
        return 0
    else:
        print("\n✗ 失败")
        return 1

if __name__ == "__main__":
    sys.exit(main())
PYEOF
    chmod +x "${INSTALL_DIR}/create_channel.py"

    # 运行创建渠道脚本
    python3 "${INSTALL_DIR}/create_channel.py" \
        --newapi-url "$NEWAPI_URL" \
        --token "$NEWAPI_TOKEN" \
        --gemini-url "$GEMINI_B2API_URL" \
        --gemini-key "$GEMINI_ADMIN_KEY" \
        --test || {
        log_warn "渠道创建/更新失败，请手动在 New-API 面板配置"
    }
}

# ─────────────────────── 部署聊天界面 ───────────────────────

deploy_chat_ui() {
    log_step "部署聊天界面 (ChatGPT-Next-Web)..."
    
    mkdir -p "${INSTALL_DIR}/chat-ui"
    cd "${INSTALL_DIR}/chat-ui"
    
    # 生成 docker-compose.yml
    cat > docker-compose.yml << EOF
services:
  chatgpt-next-web:
    image: yidadaa/chatgpt-next-web:latest
    container_name: chatgpt-next-web
    restart: always
    ports:
      - "${CHAT_UI_PORT}:3000"
    environment:
      - OPENAI_API_KEY=${NEWAPI_TOKEN}
      - BASE_URL=${NEWAPI_URL}
      - CUSTOM_MODELS=-all,+gemini-2.5-flash,+gemini-2.5-pro,+gemini-3-flash-preview,+gemini-3-pro-preview,+gemini-3.1-pro-preview,+gemini-auto
      - DEFAULT_MODEL=gemini-2.5-flash
      - HIDE_USER_API_KEY=1
      - CODE=${CHAT_UI_PASSWD}
    networks:
      - chat-network

networks:
  chat-network:
    driver: bridge
EOF

    # 启动服务
    docker-compose down 2>/dev/null || true
    docker-compose up -d || die "聊天界面启动失败"
    
    log_info "聊天界面部署完成"
}

# ─────────────────────── 防火墙配置 ───────────────────────

setup_firewall() {
    log_step "配置防火墙..."
    
    if command -v firewall-cmd &>/dev/null && firewall-cmd --state &>/dev/null; then
        firewall-cmd --permanent --add-port=${CHAT_UI_PORT}/tcp >> "${LOG_FILE}" 2>&1 || true
        firewall-cmd --reload >> "${LOG_FILE}" 2>&1 || true
        log_info "firewalld 已放行端口 ${CHAT_UI_PORT}"
    elif command -v ufw &>/dev/null; then
        ufw allow ${CHAT_UI_PORT}/tcp >> "${LOG_FILE}" 2>&1 || true
        log_info "ufw 已放行端口 ${CHAT_UI_PORT}"
    fi
}

# ─────────────────────── 打印结果 ───────────────────────

print_result() {
    local ip
    ip=$(curl -sf --max-time 5 http://ipinfo.io/ip 2>/dev/null || \
         curl -sf --max-time 5 http://ifconfig.me 2>/dev/null || \
         hostname -I 2>/dev/null | awk '{print $1}' || \
         echo "YOUR_IP")

    echo ""
    echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
    echo -e "${GREEN}  Gemini + New-API + 聊天界面 部署完成${NC}"
    echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
    echo ""
    echo -e "${CYAN}【New-API】${NC}"
    echo "  地址:  http://${ip}:3000"
    echo ""
    echo -e "${CYAN}【聊天界面】${NC}"
    echo "  地址:  http://${ip}:${CHAT_UI_PORT}"
    [ -n "$CHAT_UI_PASSWD" ] && echo "  密码:  ${CHAT_UI_PASSWD}"
    echo ""
    echo -e "${CYAN}【API 调用】${NC}"
    echo "  Endpoint: http://${ip}:3000/v1/chat/completions"
    echo "  Token:    ${NEWAPI_TOKEN:0:20}..."
    echo ""
    echo -e "${CYAN}【管理命令】${NC}"
    echo "  查看状态:  docker ps | grep -E 'new-api|chatgpt'"
    echo "  查看日志:  docker logs -f chatgpt-next-web"
    echo "  重启界面:  cd ${INSTALL_DIR}/chat-ui && docker-compose restart"
    echo ""
    echo -e "${YELLOW}注意: 云服务器请确认安全组已放行端口 3000 和 ${CHAT_UI_PORT}${NC}"
    echo -e "${GREEN}═══════════════════════════════════════════════════════════${NC}"
}

# ─────────────────────── 主流程 ───────────────────────

main() {
    COMMAND="${1:-all}"
    shift 2>/dev/null || true
    
    # 解析参数
    while [[ $# -gt 0 ]]; do
        case $1 in
            --newapi-url)    NEWAPI_URL="$2"; shift 2 ;;
            --newapi-token)  NEWAPI_TOKEN="$2"; shift 2 ;;
            --gemini-url)    GEMINI_B2API_URL="$2"; shift 2 ;;
            --gemini-key)    GEMINI_ADMIN_KEY="$2"; shift 2 ;;
            --chat-port)     CHAT_UI_PORT="$2"; shift 2 ;;
            --chat-passwd)   CHAT_UI_PASSWD="$2"; shift 2 ;;
            -h|--help)       usage ;;
            *)               shift ;;
        esac
    done

    # 生成默认密码
    [ -z "$CHAT_UI_PASSWD" ] && CHAT_UI_PASSWD=$(tr -dc 'a-z0-9' < /dev/urandom | head -c 8)

    mkdir -p "$(dirname "${LOG_FILE}")" "${INSTALL_DIR}"
    echo "=== 部署开始: $(date) | v${SCRIPT_VERSION} ===" >> "${LOG_FILE}"

    echo ""
    echo -e "${CYAN}═══════════════════════════════════════════════════════${NC}"
    echo -e "${CYAN}  Gemini + New-API + 聊天界面 一键部署${NC}"
    echo -e "${CYAN}═══════════════════════════════════════════════════════${NC}"
    echo ""

    case "$COMMAND" in
        all)
            [ -n "$GEMINI_ADMIN_KEY" ] && register_gemini_accounts
            [ -n "$NEWAPI_TOKEN" ] && [ -n "$GEMINI_ADMIN_KEY" ] && create_newapi_channel
            deploy_chat_ui
            setup_firewall
            print_result
            ;;
        register)
            register_gemini_accounts
            ;;
        channel)
            create_newapi_channel
            ;;
        chatui)
            deploy_chat_ui
            setup_firewall
            echo ""
            echo -e "${GREEN}聊天界面已部署: http://$(hostname -I | awk '{print $1}'):${CHAT_UI_PORT}${NC}"
            ;;
        *)
            usage
            ;;
    esac
}

main "$@"
