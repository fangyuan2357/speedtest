![LibreSpeed Logo](https://github.com/librespeed/speedtest/blob/master/.logo/logo3.png?raw=true)

# LibreSpeed

**简体中文** 👈 ｜ [English](README_EN.md)

---

## 二开说明（校园网定制版）

本仓库基于 LibreSpeed v6.0.2 二次开发，核心新增 **站点配置定制系统**：学校/机构的品牌信息（校名、中英标题、页脚、校徽、隐私邮箱、校园网段标签、测速节点列表）**全部由一份挂载的 `site-config.json` 驱动**，不需要改代码、不需要重建镜像。已打包成通用镜像，任意高校克隆后放上自己的配置文件即可使用。

**关键设计：**

- 镜像内置**空白通用模板**（`docker/default-site/`，无任何学校文案与图片）；未挂载配置时以通用品牌运行
- 一校一目录：复制模板 → 填 `site-config.json` → 放校徽 → 挂载 → 重启容器，即完成定制
- 写错配置**不会崩**：JSON 语法错误自动回退"上次成功配置"或内置默认；单条网段写错只跳过该条并在启动日志告警
- 支持复杂场景：校园网段标签（测速完成后 IP 旁显示"校园网"中文标签）、多测速节点下拉选择、最近测速记录表格

### 快速开始（Docker）

本仓库提供 **两种推荐自动化部署方式**（均基于预构建多架构镜像，免改代码、免本地构建）：

#### 方式一：Rocky Linux / RHEL 系列一键脚本（单台快速落地）

无需克隆整个仓库，直接在目标服务器上下载脚本即可自动准备目录、生成随机强密码 `.env`、放行 `firewalld` 并启动验证：

```bash
curl -fsSL https://raw.githubusercontent.com/fangyuan2357/speedtest/master/deploy/install-rhel.sh -o install-rhel.sh
sudo bash install-rhel.sh
# 若本机尚未安装 Docker，可加 INSTALL_DOCKER=true 自动安装：
# sudo INSTALL_DOCKER=true bash install-rhel.sh
```

> 离线环境支持通过 `OFFLINE_DIR=/path/to/delivery SPEEDTEST_IMAGE=librespeed-speedtest:v6.0.2 sudo -E bash install-rhel.sh` 使用离线交付包。

#### 方式二：Ansible 跨系统自动化部署（推荐多系统 / 单台本机 / 多校集群）

支持 **Rocky / RHEL / AlmaLinux（`firewalld`）** 与 **Ubuntu / Debian（`ufw`）**，模块清晰、幂等可重复执行，支持单机本机一键跑与多校区批量纳管（详见 [`deploy/ansible/README.md`](deploy/ansible/README.md)）：

```bash
cd deploy/ansible
ansible-galaxy collection install -r requirements.yml
cp group_vars/all.yml.example group_vars/all.yml   # 填写密码、校名、网段、节点

# 单台本机直接部署（无需 SSH）
ansible-playbook -i localhost, -c local site.yml -e @group_vars/all.yml

# 多台 / 多校区远程批量部署
cp inventory.example.ini inventory.ini
ansible-playbook -i inventory.ini site.yml
```

#### 方式三：手动 Docker Compose / 本地源码构建

```bash
# 手动 Compose（使用预构建镜像）
cd deploy && cp .env.example .env && chmod 600 .env
cp -r ../docker/default-site ./site
docker compose up -d

# 或本地源码构建（国内服务器可加阿里云 APT 源加速）
docker build --build-arg APT_MIRROR=mirrors.aliyun.com -t librespeed-speedtest:local .
```

> 仓库已配置 GitHub Actions 自动构建并推送多架构镜像（`linux/amd64` / `linux/arm64` / `linux/arm/v7`）到 `ghcr.io/fangyuan2357/speedtest:latest`（以及 `:latest-alpine`）。如需同步推送到 Docker Hub，只需在仓库 Settings → Secrets → Actions 中配置 `DOCKERHUB_USERNAME` 和 `DOCKERHUB_TOKEN`（可选 `DOCKERHUB_REPO`，默认 `speedtest`）。

### site-config.json 完整字段

```json
{
  "default": {
    "name": "示例机构",
    "titleZh": "示例机构网络测速",
    "titleEn": "Example Institution Network Speed Test",
    "footerZh": "本测速服务器由示例机构提供",
    "footerEn": "Speed test server provided by Example Institution.",
    "logo": "logo.png",
    "icon": "icon.png"
  },
  "privacyEmail": "netadmin@example.edu.cn",
  "ipSegments": [
    { "cidr": "192.0.2.0/24", "zh": "校园网 A 区", "en": "Campus Network A" }
  ],
  "recentColumns": ["time", "clientIp", "node", "dl", "ul", "ping", "jitter"],
  "serverList": [
    { "name": "重庆测速点", "server": "//speedtest-chq-001.sec.edu.cn/backend" },
    { "name": "本机节点", "server": "/backend" }
  ]
}
```

| 字段 | 必填 | 作用 |
|---|---|---|
| `default.name` | ✅ | 学校显示名（校徽 alt 等） |
| `default.titleZh` | ✅ | 中文标题（页面大标题、浏览器标签） |
| `default.titleEn` | 可选 | 英文标题；缺省用 `titleZh` |
| `default.footerZh`/`footerEn` | 可选 | 页脚说明（中/英），留空则不显示 |
| `default.logo`/`icon` | 可选 | 页眉校徽 / 浏览器图标（支持 PNG/SVG/JPG/WebP/ICO），相对部署目录的路径；留空不显示 |
| `privacyEmail` | 可选 | 隐私政策联系邮箱 |
| `ipSegments` | 可选 | 校园网段标签表（`cidr` 支持 IPv4/IPv6、裸 IP 按 `/32` 或 `/128` 处理），测速完成后 IP 旁显示对应中文标签 |
| `recentColumns` | 可选 | 最近测速表格列，合法值：`time`/`clientIp`/`node`/`dl`/`ul`/`ping`/`jitter`；单节点时自动隐藏 `node` |
| `serverList` | 可选 | 测速节点列表 `[{ "name": 节点名, "server": 后端地址 }]`；`server` 支持完整 URL、`//域名` 协议相对地址、`/backend` 本机相对路径；可对单条节点补 `dlURL`/`ulURL`/`pingURL`/`getIpURL` 覆盖默认脚本路径；缺省为本机单节点 |

### 多个校园网段的配置（多校区 / 多网段）

同一学校有多个校区网段时，在 `ipSegments` 中逐条列出，测速完成后"本机 IP"旁会显示对应网段的中文标签：

```json
"ipSegments": [
  { "cidr": "10.10.0.0/16",       "zh": "主校区校园网",   "en": "Main Campus Network" },
  { "cidr": "10.20.0.0/16",       "zh": "东校区校园网",   "en": "East Campus Network" },
  { "cidr": "2001:db8:10::/48",   "zh": "主校区校园网 IPv6", "en": "Main Campus IPv6 Network" },
  { "cidr": "203.0.113.5",        "zh": "信息中心专线",   "en": "IT Center Dedicated Line" }
]
```

要点：

- `cidr` 支持 IPv4 / IPv6，也支持裸 IP（按单机 `/32` 或 `/128` 处理）
- 网段条目之间没有优先级、互不影响，各条独立生效；某条写错（如 `10.0.0.256/24`）只会被跳过并在启动日志告警，**不影响其他网段和页面显示**
- 网段标签只作用于"IP 旁的校园网中文标签"展示，不会限制谁能测速、也不会影响测速结果

### 多个测速节点的配置（多节点测速）

一个机构有多个测速服务器（如本地节点 + 赛尔网络部署的异地节点）时，在 `serverList` 中逐个列出。前端启动时会探测各节点延迟、自动选中最优节点，用户也可用页面上的"服务器"下拉框手动切换：

```json
"serverList": [
  { "name": "重庆测速点", "server": "//speedtest-chq-001.sec.edu.cn/backend" },
  { "name": "本机节点",   "server": "/backend" }
]
```

要点：

- `server` 支持三种写法：**协议相对**（`//域名/backend`，**推荐**，自动跟随页面 http/https，避免启用 HTTPS 后被浏览器混合内容策略拦截）、**完整 URL**（`https://域名/backend` 或 `http://域名/backend`）、**本机相对路径**（`/backend`，自动补全为当前站点地址）
- 远端节点需部署运行同一镜像（`MODE=backend` 或完整模式均可；本镜像已为 `MODE=backend` 兼容 `/backend` 与 `/` 两种访问路径）；每个节点默认使用 `garbage.php`/`empty.php`/`getIP.php` 标准路径，一般无需额外配置
- 只配置一个节点时，前端会自动隐藏"服务器"下拉框，不干扰普通用户
- 修改 `serverList` 后需**重启容器**生效（启动时重新生成 `server-list.json`，日志打印"N 个测速节点"）
- 测速记录会写入所选节点名称与节点域名，可在 `recentColumns` 中加入 `node` 列在最近测速表格中展示

### 常用环境变量

| 变量 | 默认 | 来源 | 作用 |
|---|---|---|---|
| `TELEMETRY` | `false` | 上游自带 | 开启测速记录入库（需配下面 DB_* 变量） |
| `DB_TYPE` / `DB_HOSTNAME` / `DB_NAME` / `DB_USERNAME` / `DB_PASSWORD` | — | 上游自带 | 测速记录数据库（postgresql / mysql / sqlite / mssql） |
| `ENABLE_STATS` | `false` | 二开新增 | 是否启用在线统计页 `/results/stats.php`（登录密码为 `PASSWORD`） |
| `MASK_RECENT_IPS` | `false` | 二开新增 | 是否在首页「最近 7 日测速记录」中对客户端 IP 脱敏（如 `10.10.*.*`），入库原始 IP 不变 |
| `REDACT_IP_ADDRESSES` | `false` | 上游自带 | 是否在入库与展示时完全抹除客户端 IP（置为 `0.0.0.0`） |
| `PASSWORD` | `password` | 上游自带 | 统计页 / 分享编辑等受保护页面的登录密码 |
| `TITLE` | `LibreSpeed` | 上游自带 | **已废弃**：不再控制页面标题，页面标题只由 `site-config.json` 的 `titleZh`/`titleEn` 决定 |
| `TITLE_ZH` / `TITLE_EN` | 空 | 二开新增 | **已废弃**：同 `TITLE`，不再控制页面标题（仅历史兼容保留声明） |
| `FOOTER_NOTICE` / `FOOTER_NOTICE_ZH` / `FOOTER_NOTICE_EN` | 空 | 二开新增 | 页脚通知（中/英） |
| `MODE` | `standalone` | 上游自带 | 部署模式：`standalone` / `frontend` / `backend` / `dual` |
| `WEBPORT` | `8080` | 上游自带 | Apache 监听端口 |
| `USE_NEW_DESIGN` | `false` | 上游自带 | 保持默认即可：首页默认进入经典测速页面（本二开的定制功能均基于该页面） |

> 来源说明：**上游自带** = LibreSpeed v6.0.2 原有变量；**二开新增** = 本仓库新增的变量。
> 标题相关变量（`TITLE`/`TITLE_ZH`/`TITLE_EN`）**已废弃**：页面标题唯一来源是 `site-config.json` 的 `titleZh`/`titleEn`（未挂载时使用镜像内置空白模板），设置这些变量不再影响页面标题。
> `FOOTER_NOTICE`/`FOOTER_NOTICE_ZH`/`FOOTER_NOTICE_EN` 行为**未变**：仍作为页脚通知回退值使用，正常定制请直接配置 `site-config.json`。

### 详细文档

- [English version](README_EN.md)
- `deploy/docker-compose.yaml` & `deploy/.env.example` —— 生产部署模板（与 [EduTech.AI 部署指南](https://www.cernet.ai/oss4campus/librespeed/librespeed.html) 对齐）
- `docker/test/README.md` —— 完整配置文档：多测速节点配置、生效方式、容错机制、排障接口
- `docker/site-config.example.json` —— 所有字段的完整填写示例（可复制修改）
- 上游文档：`doc_docker.md`（Docker 部署）、`doc.md`（PHP 手动部署）、`DEVELOPMENT.md`（开发）

---

## License

Copyright (C) 2016-2024 Federico Dossena

This program is free software: you can redistribute it and/or modify it under the terms of the GNU Lesser General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.