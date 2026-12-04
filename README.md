# 错题本 Aarron（网页小软件 / PWA）

给初一学生（示例场景：上海初一男生）使用的错题本：孩子可独立操作，并为家长提供“每一步可折叠的说明”。

## 功能概览
- 7大学科分类：语文、数学、英语、物理、化学、道法、历史
- 错题新增/编辑/查看/删除（支持拍照/从相册选择试卷照片，保存在本机）
- 可选接入 **Deepseek（deepseek-chat）AI 辅导**：按学科范围规则生成引导/提示/讲解，并可一键追加到“AI辅导记录”（需自备 API Key，保存在本机浏览器）
- 数据保存在浏览器本地（IndexedDB），**离线可查看已保存内容**（AI 辅导需要联网）
- 支持“添加到主屏幕/安装为应用”（PWA manifest 已提供基础配置）
- **跨设备过渡方案**：导出备份（JSON，可能包含图片）→ 在另一设备导入备份（手动）

> 说明：当前版本为本地优先。未接入真实云端自动同步；云端自动同步需后续接入 BaaS/自建后端（见文末）。

## 环境要求
- Node.js 18+（建议）
- npm / pnpm / yarn 均可

## 本地运行
```bash
cd "Review Notebook"
npm install
npm run dev
```
浏览器打开终端提示的地址（通常是 `http://localhost:5173`）。

Windows 也可以直接双击项目里的 **`启动.bat`**（首次仍建议先在终端执行一次 `npm install`，或在 bat 窗口里先按提示处理）。

## 构建生产包
```bash
npm run build
npm run preview
```

## 安装到桌面/主屏幕（PWA）
- **电脑（Chrome/Edge）**：地址栏右侧可能出现“安装”图标，或菜单中选择“安装此站点为应用”。
- **手机/平板（iOS/Android）**：用浏览器打开后，选择“添加到主屏幕/安装应用”。

> 注：不同浏览器/系统表现略有差异；iOS 对部分 PWA 能力有限制，属平台差异。

## iPad 和手机如何使用（本地开发方式）
前提：iPad/手机和**运行本项目的电脑在同一个 Wi‑Fi** 下。

1. 在电脑上启动项目（`npm run dev` 或双击 `启动.bat`）。看到类似 `Local: http://localhost:5173/`。
2. 查看电脑的局域网 IP（Windows：在 CMD 运行 `ipconfig`，找到“IPv4 地址”，如 `192.168.1.10`）。
3. 启动项目后，终端会显示类似 `Network: http://192.168.1.10:5173/`（已默认允许局域网访问）。
4. 在 iPad/手机浏览器输入该 `http://局域网IP:5173` 地址打开。也可以在电脑上打开页面后点击“生成局域网访问二维码”，用手机扫码进入（页面会自动提示你当前是 localhost 还是局域网地址）。
5. 可选择“添加到主屏幕”，之后像 App 一样点击图标使用。
6. 数据保存在**各自设备的浏览器本地**（IndexedDB）。要把电脑里的记录带到手机/iPad：用“导出备份(JSON)”→传文件→在手机/iPad浏览器里“导入备份”。（自动多端同步需要后续接入云端方案。）

如果你希望我把 `package.json` 里的 `dev` 脚本改成默认 `--host`（方便手机访问），我也可以顺手改掉。

## 数据与备份（重要）
- 数据默认只保存在当前设备浏览器中。清理浏览器站点数据可能导致记录丢失。
- 若添加了试卷照片，备份 JSON 文件会明显变大，传输和导入会更慢，属正常现象。
- 跨设备迁移（当前过渡方案）：
  1. 设备A：点击“导出备份(JSON)”，保存文件。
  2. 把文件传到设备B（网盘/AirDrop/聊天工具等，注意隐私）。
  3. 设备B：点击“导入备份”，选择该 JSON 文件。

## “家长视角”说明（已组件化）
应用内关键步骤旁使用可复用组件 `src/components/ParentView.vue`，统一展示“家长视角（可折叠）”。

使用示例：

```vue
<ParentView title="家长视角：这一步在做什么">
  <p><strong>AI/系统在做什么：</strong>……</p>
  <p><strong>不超纲说明：</strong>默认不超纲；超纲需提示并在同意后展示/记录。</p>
</ParentView>
```

强调：
- 默认不超纲；如涉及超纲做法，应提示并在同意后再展示/记录，并标注“超纲拓展（非考试要求）”。
- 当前 Demo 的 AI 辅导记录为手动填写，便于你们复盘引导过程。

## 一步一步使用这个错题本（孩子 + 家长）

### 第 1 步：启动并打开
1. 在电脑上安装 Node.js（18+）。
2. 打开终端，进入项目目录：`cd "Review Notebook"`。
3. 安装依赖：`npm install`。
4. 启动：`npm run dev`，浏览器打开提示地址（如 http://localhost:5173）。

### 第 2 步：安装到桌面（可选，像 App 使用）
- 手机/平板：浏览器菜单选择“添加到主屏幕/安装应用”。
- 电脑 Chrome/Edge：地址栏或菜单里选择“安装此站点为应用”。

### 第 3 步：新增一条错题（孩子操作）
1. 点击“+ 新增错题”。
2. 选择学科（语文/数学/英语/物理/化学/道法/历史，7选1）。
3. 填“题目标题”（必填），可填“题目内容/备注”。
4. 让孩子填写“我哪里错了/卡点”（可空，但建议填）。
5. 如有辅导过程，可在“AI 辅导记录”里按“先引导→再提示→再讲解”记录；若出现超纲内容，必须标注“超纲拓展（非考试要求）”且是在同意后记录。
6. 选择状态（待巩固/已掌握），点击“保存”。

### 第 4 步：复习与管理
- 在首页列表可“查看 / 编辑 / 删除”。
- 状态用于区分“待巩固 / 已掌握”，建议定期回看“待巩固”。

### 第 5 步：跨设备迁移（当前过渡方案，不是自动同步）
1. 设备A点击“导出备份(JSON)”，保存文件。
2. 把文件传到设备B（注意隐私）。
3. 设备B点击“导入备份”选择该文件。
> 注意：这是手动操作；两边都改过同一条时可能覆盖，以你确认的版本为准。

### 第 6 步：家长怎么用“家长视角”
- 每个关键步骤旁有可折叠的“家长视角”。不懂题也能看懂：系统在做什么、有没有超纲风险、你可以怎么配合。
- 建议和孩子约定：先自己想 1–2 分钟再看提示/辅导记录。

## 部署到静态托管（不需要电脑一直开着，推荐用于 iPad/手机日常使用）
部署后你会得到一个网址，iPad/手机随时打开即可，不依赖家里电脑开机。**数据仍保存在每台设备浏览器本地**（IndexedDB），不同设备要迁移请用“导出/导入备份”。

### 先在本地确认可构建
在 `Review Notebook` 目录执行：
```bash
npm install
npm run build
```
成功后会生成 `dist` 文件夹。

### 方案 3：GitHub Pages（你选择的方式）
> 前提：你有 GitHub 账户，并会把代码推到 GitHub 仓库。

#### 情况 A：仓库名为 `你的用户名.github.io`（个人主页仓库）
- `vite.config.js` 中 **不需要改 base**（保持默认 `/`）。
- 部署后访问：`https://你的用户名.github.io/`

#### 情况 B：普通仓库（例如仓库名 `review-notebook`）
- 需要在 `vite.config.js` 里设置 `base` 为仓库名路径，例如：
  ```js
  import { defineConfig } from 'vite'
  import vue from '@vitejs/plugin-vue'

  export default defineConfig({
    base: '/review-notebook/',
    plugins: [vue()],
  })
  ```
- 部署后访问：`https://你的用户名.github.io/review-notebook/`

#### 推荐：用 GitHub Actions 自动部署（每次 push 自动更新）
1. 在 GitHub 新建仓库，把本项目代码推上去（确保 `Review Notebook` 内的文件在仓库中；可将仓库根设为 `Review Notebook`，或在 Actions 里指定工作目录）。
2. 在仓库里创建文件 `.github/workflows/deploy.yml`（内容见下方示例）。
3. 仓库 Settings → Pages → Build and deployment 选择 **GitHub Actions**。
4. 推送代码到 `main`（或 `master`）分支后，Actions 会自动构建并发布。

示例 `deploy.yml`（仓库根即 `Review Notebook` 内容时可用；若仓库根包含上级文件夹，请把 `working-directory` 改为 `Review Notebook` 并调整 `path`）：
```yaml
name: Deploy to GitHub Pages

on:
  push:
    branches: [ "main" ]
  workflow_dispatch:

permissions:
  contents: read
  pages: write
  id-token: write

concurrency:
  group: "pages"
  cancel-in-progress: true

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: 20
          cache: npm
      - run: npm ci
      - run: npm run build
      - uses: actions/upload-pages-artifact@v4
        with:
          path: ./dist

  deploy:
    environment:
      name: github-pages
      url: ${{ steps.deployment.outputs.page_url }}
    runs-on: ubuntu-latest
    needs: build
    steps:
      - id: deployment
        uses: actions/deploy-pages@v4
```

> 如果你的仓库根不是 `Review Notebook`（例如仓库根还有别的文件夹），需要在 workflow 里给 `npm ci` / `npm run build` 加 `working-directory: Review Notebook`，并把 `path: ./dist` 改为 `path: ./Review Notebook/dist`。

#### 备选：手动上传 dist
1. 本地 `npm run build` 生成 `dist`。
2. 把 `dist` 里的内容上传到 GitHub Pages 的发布分支/目录（较麻烦，不推荐新手）。

### 其他说明
- **HTTPS**：GitHub Pages 默认 HTTPS，iPad/手机拍照等功能更稳定。
- **数据不互通**：部署后各设备浏览器数据独立，如需迁移用“导出备份(JSON) → 导入备份”。
- **真正多设备自动同步**：需后续接入云端（BaaS/自建后端）+ 登录，本项目当前未包含。

## 后续可扩展方向（云端/登录）
当你决定云端方案后，可在此工程基础上增加：
- 账号登录（手机号/邮箱等，取决于你选择的服务）
- 云端数据库 + 文件存储（错题图片）
- 离线队列 + 同步冲突策略（建议先“最后更新时间优先”，并提示用户）

当前不建议用夸克网盘直接做结构化多端同步（缺少合适的应用级同步能力）。

## 项目结构（简要）
- `index.html` / `src/main.js` / `src/App.vue`：主界面与流程
- `src/components/ParentView.vue`：家长视角折叠组件（可复用）
- `src/db.js`：IndexedDB 存储与导出/导入备份
- `public/manifest.webmanifest`：PWA 安装清单
