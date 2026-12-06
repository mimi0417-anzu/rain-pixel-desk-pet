# Rain Pixel Desk Pet · 像素小黑狗桌面宠物

一只专为 Windows 11 & Antigravity 打造的**超轻量复古像素风灰黑琥珀眼小狗桌宠**：零重型框架依赖（纯 Windows 原生 WPF + 像素精灵），支持 **Antigravity 官方 Hooks 实时联动（0 Token 消耗）**、**全 8 态无缝摇尾巴**、**稳坐双爪交替敲键盘**以及**自由混搭换装间**。

![8 动作像素精灵预览](./assets/cutout-check.png)

## 核心特性

- **8 个活体像素动作 + 全 8 态真实摇尾巴**
  - `idle`（高冷看家）：定时自然眨眼 + 悠闲慢摇尾巴
  - `typing`（回消息打字）：稳坐不动、左右小白爪交替敲键盘 + 粉蓝键帽闪灯 + 中速摇尾巴
  - `working`（专业干活）：戴圆框黑眼镜交替敲键盘 + 镜片白色斜反光
  - `happy`（开心笑眼）：弯弯笑眼 + 飘浮迷你小粉心 + 螺旋桨高频狂摇尾巴
  - `sleep`（趴桌打盹）：鼻尖吹出随呼吸缩放的浅蓝像素鼻涕泡 + 睡梦极慢偶晃尾巴
  - `qaq`（委屈飞机耳）：眼角浅蓝像素小泪珠循环滑落 + 轻抖
  - `hungry`（星星眼小吃货）：嘴角亮晶晶像素小口水伸缩 + 兴奋狂甩尾巴
  - `cool`（戴墨镜装高冷）：墨镜镜片定时闪白反光 + 表面不动但尾巴偷偷高频狂摇
- **小狗换装间（右键自由混搭并自动记忆）**
  - 头饰单选：樱花粉蝴蝶结 / 金色欧皇小皇冠 / 耳边小樱花 / 头顶小嫩芽 / 天使金色光环
  - 可叠加挂件：玫瑰粉小领结 / 飘浮像素小爱心 / 闪亮像素小星星
- **轻量不占空间**
  - 支持 **超迷你 56px / 标准迷你 72px / 稍大 92px** 三档体型切换
  - 默认**仅在 Antigravity 窗口前台时自动现身并贴合输入框上方**，切去玩游戏或其他应用时自动隐身，零遮挡
- **Antigravity 官方 Hooks 实时联动（0 Token、零宿主注入）**
  - 通过 `plugins/desk-pet-bridge` 的官方 `SessionStart` / `PreInvocation` / `PostToolUse` / `Stop` 钩子实时写入本地 `state.json`，对话开始打字、调工具排查、聊到美食/游戏/夸夸/累了自动触发对应表情与清爽碎碎念气泡。

## 快速开始

1. **直接启动桌宠**（Windows 10 / 11，无需安装任何依赖）：
   - 双击根目录下的 `启动小狗桌宠.bat`（或 `Launch-Pet.vbs`）即可无黑框启动。
   - **左键单击**：摸摸头撒娇；**左键拖拽**：自由微调停靠位置并自动记忆；**右键菜单**：打开换装间、预览全部 8 个动作、切换体型或退出。
2. **启用 Antigravity 实时联动（可选）**：
   - 将 `plugins/desk-pet-bridge/` 复制到 `~/.gemini/config/plugins/desk-pet-bridge/`；
   - 确保 `plugins/desk-pet-bridge/scripts/hook-bridge.mjs` 中的 `STATE_DIR` 指向你的桌宠所在目录；
   - 新开一个 Antigravity 对话窗口即可自动生效。

## 目录结构

```text
rain-pixel-desk-pet/
├── pet.ps1                        # Windows 原生 WPF 像素桌宠主程序
├── quotes.json                    # 清爽版待机与互动台词库
├── Launch-Pet.vbs                 # 无黑框静默启动脚本
├── 启动小狗桌宠.bat                # 双击一键启动入口
├── sprites_v3/                    # 31 帧无缝摇尾 + 双爪敲键盘 + 眨眼透明像素精灵
├── accessories/                   # 8 款像素换装间透明配饰
├── originals/                     # 3 张高清珍藏原图
├── assets/                        # README 预览图
├── plugins/desk-pet-bridge/       # Antigravity 官方 Hooks 实时联动插件
├── cut-sprites.ps1                # 外边界泛洪抠透明底工具脚本
├── build-animated-sprites.ps1     # 无缝摇尾与双爪打字帧生成脚本
└── build-accessories.mjs          # 像素配饰生成脚本（纯 Node 零依赖）
```
