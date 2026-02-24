# Gemini + New-API + 聊天界面 一键部署

将免费 Gemini API 接入 New-API 并部署聊天界面的完整方案。

## 架构说明

```
┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│  Gemini B2API   │────▶│    New-API      │────▶│   聊天界面       │
│  (账号池管理)    │     │  (统一API网关)   │     │ (ChatGPT-Next) │
│  :7860          │     │  :3000          │     │  :3001          │
└─────────────────┘     └─────────────────┘     └─────────────────┘
       │                                               │
       └────────────── 免费 Gemini API ────────────────┘
```

## 快速开始

### 一键部署全部

```bash
curl -fsSL https://raw.githubusercontent.com/zorazeroyzz/gemini-newapi-chat/main/deploy.sh | sudo bash -s all \
  --newapi-token "sk-xxxx" \
  --gemini-key "your-gemini-admin-key" \
  --chat-passwd "your-password"
```

### 分步部署

**1. 只部署聊天界面（如果已有 New-API）**
```bash
sudo bash deploy.sh chatui \
  --newapi-url "http://localhost:3000" \
  --newapi-token "sk-xxxx" \
  --chat-port 3001 \
  --chat-passwd "password"
```

**2. 只创建 New-API 渠道**
```bash
sudo bash deploy.sh channel \
  --newapi-url "http://localhost:3000" \
  --newapi-token "sk-xxxx" \
  --gemini-url "http://localhost:7860" \
  --gemini-key "gemini-admin-key"
```

**3. 自动注册 Gemini 账号**
```bash
sudo bash deploy.sh register \
  --gemini-url "http://localhost:7860" \
  --gemini-key "gemini-admin-key"
```

## 前置要求

1. **已部署 gemini-business2api** (端口 7860)
   - 提供 Gemini API 账号池
   - 管理员密钥用于自动注册

2. **已部署 new-api** (端口 3000)
   - 提供统一 API 网关
   - 管理员 Token 用于创建渠道

## 参数说明

| 参数 | 说明 | 默认值 |
|------|------|--------|
| `--newapi-url` | New-API 地址 | http://localhost:3000 |
| `--newapi-token` | New-API 管理员 Token | - |
| `--gemini-url` | Gemini B2API 地址 | http://localhost:7860 |
| `--gemini-key` | Gemini B2API 管理员密钥 | - |
| `--chat-port` | 聊天界面端口 | 3001 |
| `--chat-passwd` | 聊天界面访问密码 | 自动生成 |

## 部署后访问

| 服务 | 地址 | 说明 |
|------|------|------|
| New-API | http://你的IP:3000 | 渠道管理、Token 管理 |
| 聊天界面 | http://你的IP:3001 | 对话界面 |
| API 端点 | http://你的IP:3000/v1/chat/completions | OpenAI 兼容格式 |

## 支持的模型

部署后聊天界面自动配置以下模型：

- `gemini-2.5-flash` (默认)
- `gemini-2.5-pro`
- `gemini-3-flash-preview`
- `gemini-3-pro-preview`
- `gemini-3.1-pro-preview`
- `gemini-auto`

## 管理命令

```bash
# 查看所有服务状态
docker ps | grep -E 'new-api|chatgpt'

# 查看聊天界面日志
docker logs -f chatgpt-next-web

# 重启聊天界面
cd /opt/gemini-newapi-chat/chat-ui && docker-compose restart

# 停止聊天界面
cd /opt/gemini-newapi-chat/chat-ui && docker-compose down
```

## 手动配置渠道（如果脚本失败）

1. 登录 New-API 管理面板
2. 进入「渠道」→「添加渠道」
3. 填写以下信息：
   - 类型: Gemini
   - 名称: Gemini API Pool
   - 密钥: gemini-business2api 的管理员密钥
   - 代理: http://你的IP:7860
   - 模型: 勾选所有 gemini 模型

## 注意事项

1. **防火墙**: 确保放行 3000、3001 端口
2. **安全组**: 云服务器需要在控制台放行端口
3. **Gemini B2API**: 需确保服务运行且管理员密钥正确
4. **网络**: 脚本会自动使用系统代理（如果配置了）

## 故障排查

**聊天界面无法连接 New-API**
```bash
# 检查 New-API 是否运行
curl http://localhost:3000/api/status

# 检查聊天界面容器日志
docker logs chatgpt-next-web
```

**渠道测试失败**
```bash
# 手动测试 API
curl http://localhost:3000/v1/chat/completions \
  -H "Authorization: Bearer sk-your-token" \
  -H "Content-Type: application/json" \
  -d '{"model": "gemini-2.5-flash", "messages": [{"role": "user", "content": "Hi"}]}'
```

## 系统要求

- Linux (OpenCloudOS 9 / Ubuntu 20+ / Debian 10+)
- Docker & Docker Compose
- 内存: 512MB+
- 磁盘: 1GB+

## License

MIT
