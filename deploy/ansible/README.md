# LibreSpeed Ansible 自动化部署指南

本目录提供面向高校校园网的 **跨系统、幂等、模块化** Ansible 部署方案，同时支持 **单台服务器本机部署** 与 **多校区 / 多校节点批量部署**。

## 特性与阶段划分

Playbook 按 5 个清晰阶段执行（支持 `--tags` 按需单独跑某一阶段）：

| 阶段 | 文件 | Tag | 作用 |
|---|---|---|---|
| Stage 1 | `01-preflight.yml` | `preflight` | 校验强密码与端口、检查 Docker / Compose（可选跨 RHEL/Debian 自动安装 Docker CE） |
| Stage 2 | `02-config.yml` | `config` | 渲染 `.env`（权限 `0600`）、`docker-compose.yaml`、`site/site-config.json`，分发初始化 SQL 与校徽 |
| Stage 3 | `03-firewall.yml` | `firewall` | 自动检测宿主机防火墙：**Rocky/RHEL 走 `firewalld`**，**Ubuntu/Debian 走 `ufw`**，幂等放行端口 |
| Stage 4 | `04-deploy.yml` | `deploy` | 拉取镜像并 `docker compose up -d`；仅站点配置或校徽变更时自动触发 handler 重启 `speedtest` |
| Stage 5 | `05-verify.yml` | `verify` | 探活首页与 `/site-config.php?action=config`（或远端 `MODE=backend`），并验证 PostgreSQL 建表就绪 |

---

## 准备工作

```bash
cd deploy/ansible

# 1. 安装防火墙模块所需集合（若已安装完整版 ansible 套件通常已内置）
ansible-galaxy collection install -r requirements.yml

# 2. 复制全局配置并填入学校信息与强密码
cp group_vars/all.yml.example group_vars/all.yml
# 生产环境建议用 ansible-vault 加密敏感变量：
# ansible-vault encrypt group_vars/all.yml
```

---

## 方式 A：单台服务器本机部署（无需 SSH）

直接登录到目标测速服务器（Rocky / RHEL / Ubuntu / Debian 均可），克隆仓库或拷贝 `deploy/ansible/` + `results/telemetry_postgresql.sql` 后执行：

```bash
ansible-playbook -i localhost, -c local site.yml -e @group_vars/all.yml
```

> 若服务器尚未安装 Docker，可追加 `-e librespeed_install_docker=true` 自动安装。

---

## 方式 B：单台或多台远程批量部署（运维机 SSH 统管）

```bash
# 1. 复制主机清单，填入一台或多台目标服务器 IP 与 SSH 用户
cp inventory.example.ini inventory.ini

# 2. 如需为不同校区/学校定制独立文案、网段或部署 MODE=backend 纯测速节点，
#    参考 host_vars/campus-a.example.yml 创建 host_vars/<主机名>.yml

# 3. 批量下发部署（先 --check 演练，确认无误再正式执行）
ansible-playbook -i inventory.ini site.yml --check
ansible-playbook -i inventory.ini site.yml
```

---

## 常见日常运维操作

```bash
# 仅更新学校文案 / 校徽 / 网段表并自动重启测速容器（不动数据库与防火墙）
ansible-playbook -i inventory.ini site.yml --tags config,verify

# 仅对某一台主机执行
ansible-playbook -i inventory.ini site.yml -l campus-east

# 仅更新防火墙规则
ansible-playbook -i inventory.ini site.yml --tags firewall

# 内网离线环境（已提前 docker load 镜像，不在线 pull）
ansible-playbook -i inventory.ini site.yml -e librespeed_pull_image=false -e librespeed_image=librespeed-speedtest:v6.0.2
```
