# 空间造物局 · SpaceMaker

交互式空间布置与方案编辑 HarmonyOS App。学生作为设计师，为**宿舍、社团展位或小型活动空间**在二维画布上摆放、调整和管理物件，形成可重新编辑的空间方案。仅二维平面布置，不涉及 3D 建模。

## 一、已实现功能

- **2 种空间底图**：宿舍（dorm）、社团展位（booth）。
- **8 种可用物件**：桌子、椅子、柜子、展架、绿植、标识牌、上床下桌、洗手台，各有默认尺寸与配色。
- **房间区域**：可新建命名房间（四周以墙体描边表示），支持选中、拖动、拖拽四角手柄缩放、按钮缩放、回界、删除与重命名；家具摆放在房间内。
- **物件编辑**：添加、点击选中、单指拖动、拖拽四角手柄调整尺寸、按钮 / 双指捏合缩放、按钮 / 双指旋转、删除；工具条“清空”可二次确认后移除当前方案全部物件与房间（物件可撤销恢复）。
- **物件锁定 / 解锁**：选中物件可锁定，锁定后禁止拖动、缩放、旋转、翻转与删除（仍可选中查看），锁定物件以灰色描边与 🔒 标记区分；解锁后可继续编辑。
- **水平翻转**：选中物件一键左右镜像，仅形状镜像、文字保持正向，翻转状态随方案持久化。
- **撤销 / 重做**：按方案隔离的历史栈，最多保留 30 步，可修正误操作。
- **冲突反馈**：
  - 越出画布边界 → 橙色描边 + 状态条提示，支持“回界”一键拉回；
  - 物件明显重叠 → 红色描边 + 状态条提示重叠处数。
- **方案管理**：命名新建（空名 / 重名 / 超长名校验）、列表内重命名（排除自身同名）、列表缩略预览（房间描边 + 家具按类别配色、按真实坐标与比例映射）、重新打开继续编辑、二次确认删除。
- **手动保存与持久化**：编辑过程只修改内存、不自动落盘，点击“保存”才写入 Preferences；存在越界 / 重叠冲突时拦截保存；完全退出进程后重新打开，已保存的布局可完整恢复。
- **方案导出 / 导入**：单个方案可导出为 JSON 复制到剪贴板；粘贴 JSON（方案数组或单个方案）解析校验后导入，自动分配新 id，重名自动加“副本”后缀。
- **界面风格**：统一蓝白配色、卡片圆角与轻阴影、按钮主次 / 危险分级；启动页与列表页使用背景图，资源位于 `entry/src/main/resources/base/media/page_bg.png`，用同名图片覆盖即可更换背景。
- **应用图标**：桌面图标为分层图标（底层 `background.png` + 前景 `foreground.png`），启动窗图标为 `startIcon.png`；当前为占位素材，可按"三、应用图标资源"小节同名覆盖替换。
- **自动化测试**：18 条本地单元测试，覆盖正常、边界、异常场景。
- **技术运用**：ArkUI 布局与状态管理、Canvas 网格背景绘制、Pan / Pinch / Rotation 手势与按钮结合、Preferences 数据持久化、Hypium 单元测试。

## 二、开发环境

| 项 | 版本 / 说明 |
| --- | --- |
| IDE | DevEco Studio 5.0.5 |
| 系统 | HarmonyOS，Stage 模型 |
| 兼容 / 目标 SDK | 5.0.5(17)（API 17） |
| 开发语言 | ArkTS / ArkUI |
| 测试框架 | @ohos/hypium 1.0.21 |
| 运行设备 | HarmonyOS 手机 / 平板 / 2in1 模拟器或真机 |

## 三、目录结构

```
SpaceMaker/
├── AppScope/app.json5                 # 应用包名、版本、名称
├── build-profile.json5                # 工程级 SDK 与构建配置
├── oh-package.json5                   # 工程依赖（hypium 等）
├── hvigorfile.ts / hvigor/            # hvigor 构建脚本
├── entry/
│   ├── build-profile.json5             # 模块构建配置（stageMode）
│   ├── oh-package.json5
│   └── src/
│       ├── main/
│       │   ├── module.json5           # 模块与 Ability 注册
│       │   ├── ets/
│       │   │   ├── entryability/      # EntryAbility（初始化持久化）
│       │   │   ├── entrybackupability/ # 备份恢复 Ability
│       │   │   ├── model/             # SpaceModel：类型、常量、元数据
│       │   │   ├── utils/             # Geometry 几何规则、ModelRules 业务规则
│       │   │   ├── manager/           # HistoryManager 撤销重做、SchemeRepository 仓储
│       │   │   ├── pages/             # Index 启动页、SchemeListPage 列表、CanvasEditPage 编辑（物件节点内联于编辑页）
│       │   └── resources/            # 字符串、颜色、背景图 page_bg.png、路由 profile；media/ 内含图标 background/foreground/startIcon.png 与 layered_image.json
│       ├── test/                      # 本地单元测试（Hypium）
│       └── ohosTest/                  # 仪器测试占位
├── docs/
│   ├── 软件需求说明书.md               # 需求、模块、数据模型、接口、分工、测试、验收
│   └── screenshots/                   # 运行截图与录屏存放目录
└── README.md
```

## 四、应用图标资源（占位素材，可自行替换）

图标资源均位于 `entry/src/main/resources/base/media/`，当前为占位素材，替换同名文件即可更换，无需改业务代码：

| 文件 | 建议尺寸 | 用途 | 被谁引用 |
| --- | --- | --- | --- |
| `background.png` | 1024×1024 | 分层图标底层：纯色或渐变背景 | `layered_image.json` → `background` |
| `foreground.png` | 1024×1024 | 分层图标前景：**透明底 PNG**，主图案居中 | `layered_image.json` → `foreground` |
| `layered_image.json` | — | 前后两层合成配置，一般不需要改动 | `AppScope/app.json5` 与 `module.json5` 的 `icon` |
| `startIcon.png` | 144×144 | 应用启动窗（启动页占位）图标 | `module.json5` 的 `startWindowIcon` |

替换步骤：

1. 准备与上表**同名、同尺寸的 PNG 图片**；
2. 直接覆盖 `base/media/` 下对应文件；
3. 前景图注意：使用透明底，主要图案放在中心约 66% 安全区，四周留边，避免被系统圆角 / 遮罩裁掉；
4. 在 DevEco 中 Rebuild 后运行即可看到新图标。

> 说明：`AppScope/app.json5` 的 `icon` 与 `entry/.../module.json5` 中 Ability 的 `icon` 都指向 `$media:layered_image`，两处保持一致。若你想直接用一整张整图当图标（不分层），可把这两处的 `"icon": "$media:layered_image"` 改为 `"$media:你的单图名"`，并把图片放入 `media/` 目录；`startWindowIcon` 可单独替换为你的启动窗图标。

## 五、运行方法

1. 用 DevEco Studio 打开本工程根目录 `SpaceMaker/`，等待工程同步（ohpm 依赖自动安装）。
2. 确认 `File → Project Structure` 中 SDK 为 5.0.5(17)，与本机 HarmonyOS SDK 一致。
3. 选择可用的 HarmonyOS 模拟器或已连接真机。
4. 点击运行（Run 'entry'），安装并启动应用。

### 端到端体验路径
1. 启动页点击“进入方案列表”；
2. “新建方案” → 输入名称、选择底图 → 创建并进入画布；
3. 从物件面板点选桌子 / 椅子等物件，或点“房间”新建命名房间，摆入画布；
4. 拖动定位，拖拽四角手柄或按钮 / 捏合缩放调整尺寸，按钮或手势旋转，删除多余物件；误操作可用撤销 / 重做；
5. 观察状态条与描边检查越界、重叠冲突；
6. 点击“保存”；完全退出应用进程后重新打开，进入列表打开原方案，布局与房间已恢复，可继续编辑。

## 六、截图与录屏

- 运行截图已放入 `docs/screenshots/`，对应实际文件：
  1. `00_桌面图标.png`：应用安装到桌面后的图标外观；
  2. `01_启动页.png`：启动页；
  3. `02_方案列表.png`：方案列表（含缩略预览）；
  4. `03_画布编辑.png`：画布编辑页（已摆放物件、工具条与物件面板可见）；
  5. `04_冲突反馈.png`：越界橙色 / 重叠红色描边 + 状态条；
  6. `05_重启恢复.png`：退出重启后重新打开，方案物件与房间布局完整恢复。
- 项目展示录屏：`demo.mp4`，覆盖“新建 → 摆放物件 → 调整布局 → 检查冲突 → 保存 → 退出重启 → 恢复”完整流程。

> 截图 / 录屏均在模拟器或真机上实际运行后采集；“退出重启后重新打开恢复”环节同时由 `05_重启恢复.png` 与 `demo.mp4` 展示。

## 七、自动化测试

- 本地单元测试位于 `entry/src/test/SpaceMaker.test.ets`，共 18 条用例：

| 类型 | 覆盖内容 |
| --- | --- |
| 正常 | 界内判定、重叠判定、撤销重做往返、序列化往返（含房间）、冲突报告、合法名称、房间名校验、锁定 / 翻转状态序列化往返保留 |
| 边界 | 四向越界、缩放最小尺寸 / 画布上限、贴边分离、角度归一化、回界钳制 |
| 异常 | 空栈撤销重做、历史隔离、空名 / 重名 / 超长名、损坏 JSON、旧版本缺 rooms 字段兼容、旧数据缺 locked / flipX 字段兜底、导入 JSON 损坏 / 非法方案过滤 |

- 运行方式：DevEco Studio 中右键 `entry/src/test` 目录运行本地单元测试；或在配置好 hvigor / ohpm 的命令行环境执行对应测试任务。
- 仪器测试占位见 `entry/src/ohosTest`，可在真机上补充页面入口与跳转断言。

## 八、需求对照

| 题目要求 | 实现位置 |
| --- | --- |
| 2 种底图 / 8 种物件 + 房间区域 | `model/SpaceModel.ets` 中 `BG_METAS`、`ITEM_METAS`、`Room` |
| 添加 / 选中 / 拖动 / 手柄拖拽缩放 / 按钮与捏合缩放 / 旋转 / 删除 | `pages/CanvasEditPage.ets`（物件节点内联渲染 + 手势 / 按钮编辑） |
| 房间新建 / 命名 / 拖动 / 手柄拖拽缩放 / 按钮缩放 / 重命名 / 删除 | `pages/CanvasEditPage.ets`（房间区域内联渲染 + 命名弹窗） |
| 撤销 / 重做 | `manager/HistoryManager.ets` |
| 边界 / 重叠反馈 | `utils/Geometry.ets`、`utils/ModelRules.ets`、编辑页状态条与描边 |
| 方案命名保存 / 预览 / 重开编辑 | `pages/SchemeListPage.ets` |
| 方案导出 / 导入 JSON | `pages/SchemeListPage.ets`（剪贴板导出 + JSON 解析校验导入）、`utils/ModelRules.ets` |
| 物件锁定 / 解锁、水平翻转 | `pages/CanvasEditPage.ets`（锁定拦截 + 翻转按钮与镜像渲染）、`model/SpaceModel.ets` |
| 缩略图按真实坐标精细绘制 | `pages/SchemeListPage.ets`（`Thumbnail` 按类别配色 + 坐标 / 比例映射） |
| 数据持久化、重启恢复 | `manager/SchemeRepository.ets`（Preferences） |
| Canvas 绘制 | 编辑页画布背景 Canvas 网格（`CanvasEditPage.ets`） |
| 自动化测试 ≥ 6 条 | `entry/src/test/SpaceMaker.test.ets`（18 条） |
| 软件需求说明书 | `docs/软件需求说明书.md` |

## 九、仓库与 GitHub 协作

- 本工程根目录即为一个 Git 仓库根，`.gitignore` 已忽略 `oh_modules/`、`build/`、`.hvigor/`、`.idea/` 等本地产物。
- 本地初始化并提交（在本人已配置 Git 身份的环境中执行）：

```bash
git init
git add .
git commit -m "feat: 空间造物局 —— 空间布置与方案编辑 App"
```

- 关联课程要求的远程仓库并推送：

```bash
git remote add origin <你的仓库地址>
git branch -M main
git push -u origin main
```

- 组队协作时，每位成员使用本人账号提交；模块接口约定与分工见《软件需求说明书》第 7 节。独立完成时，本人承担整体设计、实现、集成与全部测试用例。
- 仓库需包含：ArkTS 源码、`docs/软件需求说明书.md`、自动化测试、截图录屏（放入 `docs/screenshots/`）。
