Krita 工作目录
==============================

1. 在 Krita 里打开本目录的 PNG，**按目标尺寸**改（不要缩放画布）
2. 星球/背景类：开 视图 → 环绕模式，对着 _seam/ 里的平铺预览检查接缝
3. 改完 文件 → 导出（覆盖同名文件，RGBA）
4. 回项目根目录跑：python assets/tools/check_art.py --drop art-drop
5. 通过后把 art-drop 里的图拷到 game/assets/art/ 对应路径

本次清单：
  缺    planets/enemy_0.png   （ComfyUI 还没出这张）
  缺    planets/enemy_1.png   （ComfyUI 还没出这张）
  缺    planets/enemy_2.png   （ComfyUI 还没出这张）
  缺    planets/enemy_3.png   （ComfyUI 还没出这张）
  出图  hud/panel_9slice.png   ← assets\comfy\out\stellar\hud\panel_9slice_master_00002_.png   192x192  好
  出图  vfx/hit_burst.png      ← assets\comfy\out\stellar\vfx\hit_burst_sheet_master_00003_.png   256x128  好
  出图  bg/nebula_band.png     ← assets\comfy\out\stellar\bg\nebula_band_master_00003_.png   512x256  好（接缝预览见 _seam/）
  缺    ui/icon_sheet.png     （ComfyUI 还没出这张）
