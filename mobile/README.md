# CloudCLI Mobile

一个刻意保持最小的 Flutter 客户端：**登录 → 选择项目 → 对话 → 查看进度**。

它直接复用本仓库的 CloudCLI 后端（Express REST + `/ws` 聊天网关），不包含 Git 管理、文件树、终端等桌面端功能。

## 功能

- 连接任意自托管 CloudCLI 服务（HTTP/HTTPS、可选 `API_KEY`）
- 登录；服务端首次使用时自动创建管理员账户
- 项目列表、搜索、下拉刷新
- 进入项目自动恢复最近一次会话（运行中或已结束）
- 新建会话、继续最近会话、查看历史会话
- 新建会话默认使用**无限制模式**（`bypassPermissions`）
- 流式对话：文本增量、工具调用卡片、运行状态与耗时
- 权限请求：普通工具允许 / 拒绝；`AskUserQuestion` 选项作答；`ExitPlanMode` 开始执行 / 继续规划
- 停止运行、断线自动重连、按 `lastSeq` 续播
- 多 Provider（Claude / Codex / Cursor / OpenCode，取决于服务端能力）

> 无限制模式下代理会自动执行命令和文件修改。Claude 的交互式
> `AskUserQuestion` / `ExitPlanMode` 在该模式下可能由 SDK 自动处理而不再弹窗；
> 已有会话或其它模式下弹出的选项请求由本客户端正常作答。

## 后端协议（实现依据）

所有请求都走服务端现有的 REST/WS 契约，没有新增后端代码。

### REST

| 用途 | 请求 |
| --- | --- |
| 服务状态 / 是否需要初始化 | `GET /api/auth/status` |
| 注册（仅首次） | `POST /api/auth/register` `{ username, password }` |
| 登录 | `POST /api/auth/login` `{ username, password }` → `{ success, user, token }` |
| 校验令牌 | `GET /api/auth/user` |
| 项目列表 | `GET /api/projects?sessionsLimit=20`（超时后回退到 `skipSynchronization=1`） |
| 项目会话 | `GET /api/projects/:projectId/sessions?limit=50&offset=0` |
| 分配会话 | `POST /api/providers/sessions` `{ provider, projectPath, initialMessage }` → `{ sessionId }` |
| 历史消息 | `GET /api/providers/sessions/:sessionId/messages?limit=200` |
| Provider 能力 | `GET /api/providers/capabilities` |
| 项目默认选择 | `GET /api/providers/:provider/project-selection?workspacePath=...` |
| 会话当前选择 | `GET /api/providers/:provider/sessions/:sessionId/active-model` |

认证使用 `Authorization: Bearer <token>`；配置了 `API_KEY` 的服务端同时需要 `X-API-Key`。
服务端通过 `X-Refreshed-Token` 轮换 JWT 时，客户端会自动保存新令牌。

### WebSocket

连接：`ws(s)://<host>/ws?token=<JWT>`（与 REST 同源）。

发送帧：

```json
{ "type": "chat.subscribe", "sessions": [{ "sessionId": "...", "lastSeq": 0 }] }
{ "type": "chat.send", "sessionId": "...", "content": "你好", "options": { "model": "...", "effort": "...", "permissionMode": "..." } }
{ "type": "chat.abort", "sessionId": "..." }
{ "type": "chat.permission-response", "requestId": "...", "allow": true, "updatedInput": { "answers": {} } }
```

`AskUserQuestion` 的回答通过 `updatedInput.answers` 回传：Claude 使用
“问题文本 → 答案”的映射，OpenCode 使用每个问题一个标签列表。

`options` 中的 model / effort / permissionMode 来自项目或会话已记录的选择，
因此从 Web 端延续过来的会话会沿用原来的模型和权限模式。

接收帧统一使用 `kind` 信封。客户端处理：

- `chat_subscribed`：`isProcessing` 与 `pendingPermissions`
- `stream_delta` / `stream_end`：助手文本流
- `text` / `tool_use` / `tool_result`：消息与工具进度
- `status`：运行状态行
- `permission_request` / `permission_resolved` / `permission_cancelled`
- `complete`：统一终态（成功 / 失败 / 中止）
- `error` / `protocol_error`
- `task_status`：后台任务进度
- `session_upserted` / `loading_progress`：与本客户端无关，忽略

断线后自动重连，并使用已记录的最高 `seq` 重新订阅，避免重复拉取整段历史。

## 本地运行

需要 Flutter `3.50.2`（Dart `3.14`）。

```bash
cd mobile
flutter pub get
flutter run
```

启动前请确保 CloudCLI 服务端可被手机访问，例如：

```bash
# 在服务器上
SERVER_PORT=3001 HOST=0.0.0.0 npm run server
```

然后在登录页填写 `http://<服务器局域网 IP>:3001`。

> Android 已允许明文 HTTP，iOS 已添加 ATS 例外，便于直接连接局域网内的自托管服务。
> 如果服务暴露在公网，请务必使用 HTTPS 反向代理；令牌与 API Key 不应通过明文网络传输。

## 构建

```bash
cd mobile
flutter build apk --release        # Android APK
flutter build ios --release --no-codesign  # iOS（未签名）
```

产物位置：

- Android：`build/app/outputs/flutter-apk/app-release.apk`
- iOS：`build/ios/iphoneos/Runner.app`

### GitHub Actions

工作流：[`.github/workflows/mobile.yml`](../.github/workflows/mobile.yml)

触发条件：

- 推送到 `main` 且改动 `mobile/**`
- Pull Request 改动 `mobile/**`
- 手动 `workflow_dispatch`
- `v*` 标签（例如 `v1.0.0`）

流水线包含：

1. `flutter pub get`
2. `dart format` 校验、`flutter analyze --fatal-infos`、`flutter test`
3. Android release APK
4. iOS release 未签名构建

构建完成后在 Actions 运行的 **Artifacts** 中下载：

- `cloudcli-mobile-android`
- `cloudcli-mobile-ios-unsigned`

推送 `v*` 标签时，工作流还会自动创建 GitHub Release，并将
`app-release.apk` 与 `Runner-unsigned.zip` 附加到对应版本。

### Android 测试签名

仓库内提交了一份**仅用于测试**的签名证书，保证本地和 CI 构建出的 APK
使用同一证书，可以直接覆盖安装，无需先卸载：

- keystore：`android/keystore/cloudcli-test.p12`
- 配置：`android/key.properties`
- 别名：`cloudcli-test`（密码同为 `cloudcli-test`）
- SHA-256：`60:53:17:D6:A7:DA:89:95:47:43:E1:0D:34:C8:57:49:C2:AF:6D:E5:39:31:91:3B:B2:DD:1A:75:35:07:71:E8`

`android/app/build.gradle.kts` 会在 `key.properties` 存在时使用该证书签名
release APK；文件缺失时回退到 debug 签名。

> 该证书是公开的，**不能用于 Play Store 或正式分发**。如需上架，请生成自己的
> 私有 keystore，并通过 CI Secrets 注入，不要提交到仓库。
> iOS 未签名产物需自行签名后才能安装到设备。

## 代码结构

```text
lib/
├── core/          # HTTP 客户端、安全存储、主题、格式化
├── models/        # 项目、会话、消息、权限、历史解析
├── services/      # /ws 重连客户端
├── state/         # Auth / Projects / Chat 控制器（ChangeNotifier）
├── screens/       # 登录、项目、聊天、会话选择
└── widgets/       # 消息气泡、工具卡片、权限卡、进度条、输入框
```

设计取舍：

- 只使用 `http`、`web_socket_channel`、`provider`、`shared_preferences`、
  `flutter_secure_storage` 和官方 `material_ui`，不引入重型状态/路由框架。
- 登录令牌与 API Key 存入 Keychain / EncryptedSharedPreferences，密码不落盘。
- 聊天状态以服务端 JSONL 为唯一事实来源：实时事件只负责“先显示”，
  `complete` 后静默刷新历史做对账。
- 不实现消息编辑、附件、侧问、Git/文件浏览等桌面端能力。
