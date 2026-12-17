# 四十八小时

**类型**：末日校园生存 CRPG（垂直切片）  
**形式**：HTML / JavaScript，本地静态网页运行  
**状态**：可玩原型，仍在迭代  
**我的角色**：制作人、玩法与系统设计、UI/美术方向

> 末日校园里的 15 天：白天探索、晚上准备，D15 20:00 南门等船。  
> 核心问题不是“怎么活下去”，而是“上船时你带谁走、谁还欠你、你欠谁”。

## 当前版本

- **时间**：15 天等待；D15 20:00 南门接人，港口多结局；
- **NPC**：小林、阿哲有首次对话与后续 Hub 对话；
- **名望 / 口碑**：重复对话、传话、帮助与跟随会影响 NPC 行为；高名气低口碑会触发夜间勒索；高口碑会解锁帮助与跟随；
- **港口结局**：口碑与名气决定带谁上船；
- **UI / 美术**：像素校园卡（血条、体力条、学号）、校园生活区地图、手机界面；
- **设计方向**：分期“船票留位费”是当前核心设计草案，**尚未在代码中实现**，不把它说成已上线功能。

## 画面

![生存界面](screenshots/outbreak_survival.png)

![HUD](screenshots/art_hud.png)

![校园 2F](screenshots/2f_final.png)

![手机界面](screenshots/m15_phone_home.png)

## 仓库内容

```text
index.html / main.js / ui_art.css
assets/        # 图像与界面素材
vendor/        # 本地第三方依赖
ui_card_spec/  # 校园卡 UI 规格与色板
docs/          # 玩法文档
screenshots/   # 游戏截图
```

可先读：

- [docs/GAMEPLAY_NPC_FAME.md](docs/GAMEPLAY_NPC_FAME.md)：NPC 二次对话与名望/口碑后果；
- [docs/UI_ART_PASS.md](docs/UI_ART_PASS.md)：UI / 美术迭代记录；
- [ui_card_spec/CARD_UI_SPEC.md](ui_card_spec/CARD_UI_SPEC.md)：校园卡状态 UI 规格。

## 运行

这是静态网页原型。在 `48-hours` 目录下用本地 HTTP 服务打开：

```powershell
python -m http.server 8000
# 打开 http://127.0.0.1:8000/
```

这是作品集节选，完整工程里的生成资源、临时脚本和旧版本没有全部上传；个别旧文档/旧叙事残留正在清理。

## AI 协作说明

程序主要由 AI 辅助实现（Codex / DSH 等），我负责玩法与系统设计、规则拆解、UI/美术方向、测试和迭代。项目仍在开发中，很多设计还在推演，不把它包装成完成品。
