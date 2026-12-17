# 星舵 · STELLAR HELM

**类型**：像素风太空策略 / 经营  
**引擎**：Godot 4.7.2（GDScript）  
**状态**：原型（未上线）  
**我的角色**：制作人、玩法与系统设计

> 一个 320×180 像素化的太空策略原型：驾驶一颗会自转的星球，在银河里航行、遭遇敌星、接战，再落到四层地貌的经营循环中。

## 核心设计

- **三界面枢纽**：航行（银河）→ 战斗 → 经营（四层地貌），三套界面同时挂树，用可见性与相机切换，而非场景重载；
- **时间**：1 秒 = 1 星球年（1× 下），单局 60 年，玩家可用 0.1×–100× 自己定节奏；
- **战斗三手段**：引力弹弓、狂顶边界、地表轰炸，风险与收益各不相同；
- **战后经营**：资源、地貌、科技树与战利品回收；
- **视觉**：320×180 像素化渲染，深空视差星空、程序化星云、星球表面噪声着色。

## 画面

![航行界面](screenshots/m00000000.png)

![战斗 / 界面](screenshots/m00000008.png)

![经营界面](screenshots/m00000016.png)

## 仓库内容

```text
project.godot
config/        # 参数与配置
scenes/        # Godot 场景
shaders/       # 星球与空间着色器
src/           # 主要脚本
tests/         # 测试脚本
assets/        # 游戏资产
docs/          # 设计/技术文档（节选）
art-drop/      # 美术投递文件（部分）
screenshots/   # 实机截图
```

推荐先读：

- [docs/tech-arch-v1.md](docs/tech-arch-v1.md)：技术架构；
- [docs/design-v6-battle-loop.md](docs/design-v6-battle-loop.md)：战斗闭环；
- [docs/anim-spec-v6-battle-means.md](docs/anim-spec-v6-battle-means.md)：动画与表现；
- [docs/prog-spec-v3-sim-foundation.md](docs/prog-spec-v3-sim-foundation.md)：模拟基础。

## AI 协作说明

程序由 AI 辅助实现（Godot 4.7.2 / GDScript），我负责玩法与系统设计、规则边界、体验目标、验收与迭代。这个仓库是作品集节选，完整工程（含 1.2GB+ 的开发资料、原型和夜间日志）没有全部上传。

## 已知问题

- 仍是原型，内容量与正式关卡节奏未完成；
- 数值平衡和战斗节奏需要继续迭代；
- 完整的自动化测试、可玩构建和发行包不在本仓库内。
