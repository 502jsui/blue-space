# 烽火守望 · GPT Image 美术试稿

地图美术来自 5 次内置 GPT Image 生成。地块和地图标记均为 64×64 PNG。普通关卡已接入下方的动态图集。

- `stage_atlas_64.tres` 可直接加载到 Godot 的 TileMapLayer。地形为来源 0，透明叠图为来源 1。要在当前 32 像素格长下试用，TileMapLayer 设为 0.5 倍并使用最近邻过滤。
- `terrain_atlas_64.png` 地形坐标沿用现有图集。图集内空白格未注册。
- `features_atlas_64.png` 上排是营门、堡门、旗帜。下排是红色出生点、黄色门口、点燃的烽火台。从零开始按列、行定位。地标旗帜与底座分离，红黄标记可放在高于迷雾的独立 TileMapLayer。
- `tiles/` 内是各张独立地块与透明叠图，可直接查看、单独试铺。
- `ui/` 有六张 64×64 图标和对应图集、三个不同面板、透明标题字标和主菜单背景。面板与标题均可独立排版。
- 本试稿的地形使用基础方格。道路转角和水岸过渡可以在选定画风后细化。

## 动态地块

- `animated/stage_atlas_64_animated.tres` 包含水面、草地和树林的动画，兼容原试稿的图集坐标和地形数据。每种动态地块为 8 帧，1.28 秒一轮。
- 水面同步播放，草叶和树冠的起始帧随机错开。各帧保留瓦片边沿像素，便于连续铺设。
- 关卡用的 `animated/features_atlas_64_compact_flag.png` 把地标旗缩到原来的约 72%，动态图集将旗杆底端对齐地标石座中心。
- `scripts/battle/stage_atlas.gd` 负责关卡接入。地面和营门、地标叠图以 0.5 倍和最近邻方式显示，对应当前关卡的 32 像素格长。出生和堡门位置来自瓦片自定义数据，两个标记显示在迷雾上方。

## 生成提示词

### 地形

透明画布：否

Use case: stylized-concept. Make the production TERRAIN SOURCE ATLAS for an original 2D Ming-dynasty Chinese coastal-defense tower defense game '烽火守望'. Output a square image strictly arranged as a 3 columns by 3 rows mathematical grid. The nine squares meet exactly at x=1/3,2/3 and y=1/3,2/3 of the canvas, with zero gutters, no border lines, no labels. These are nine separate, opaque, edge-to-edge top-down game tile cells, each designed to become 64x64 crisp low-res pixel art. Left to right top row: muted olive green grass with tiny darker tufts; desaturated teal shallow coastal water with subtle short horizontal foam dashes; coarse earthy warm-tan packed dirt road with tiny pebbles. Middle row: muted dry bare dirt with a low square rim of small rocks around a clear center meant for a tower; mossy low rocky slate cliffs as a top-down game map square, distinguishable from grass; dark green pine tree cluster on the same grass base as first tile. Bottom row: bare landmark ground with a small aged square stone base, no flag; darker flattened stone and compact soil at enemy entrance; warm-ochre gray-stone floor of a fortified pass at defender exit. First, second and third tiles and the bare-dirt visual center must be able to repeat many times in maps, avoid a centered vignette or frame. All nine cells must have distinct legible colors. Style: classic carefully hand-pixeled strategy game, chunky solid color clusters, tiny warm highlights, restrained saturation and contrast suitable for placing small units over. Peak rock and tree art must be contained in its own tile and seen from slightly overhead with no isometric diamonds. No dithering haze, gradients, typography, labels, characters, logos, shadows crossing cells, watermarks. Full bleed.

### 堡门、旗帜和标记

透明画布：是

Use case: stylized-concept. Transparent production SPRITE ATLAS for original 2D top-down classic pixel-art tower defense game set at fictionalized Ming coastal fortress Yongchang. Exactly 3 columns by 2 rows with equal square cells, all sprites centered and separated by extremely generous clear transparent gutters, no grid printed. Top row left: a dark red timber coastal raider camp entrance, small roof and palisade posts framing a walkway. Top center: warm gray granite battlement Ming military gate, red-brown dark tile roof in a simple Ming architectural silhouette and walk-through arch. Top right: one red Ming coastal signal pennant on a wooden pole with gold trim, isolated upright, no opaque land or scenery. Bottom left: very clear bold crimson descending map pointer with tiny gold arrow symbol, flat pixel icon. Bottom center: very clear bold amber descending map pointer with small dark gate symbol, flat pixel icon. Bottom right: isolated lit Ming stone beacon brazier in ember orange. Each sprite occupies at most 68% of its cell and must not touch others. Designed to remain readable at 64x64, flat true pixel-art clusters, dignified aged palette, dark olive neutral shadows, upper left light, no gradients. Pure alpha around all 6 sprites, no checker pattern, labels, lettering, noise, solid backdrop, illustration frame, or watermark.

### 图标与面板

透明画布：是

Use case: stylized-concept. Production UI SPRITE ATLAS for a classic hand-pixeled 2D tower defense set in a Ming-era Chinese coastal fortress. Square image, mathematical 3 columns by 3 rows, 9 isolated sprites centered within their cell, equal cell size, broad pure transparent gaps around all. Row 1 left to right: a right facing play triangle; circular restart arrow; clearly readable settings cog. Row 2 left to right: exit door with outward arrow; small Chinese gate roof as home icon silhouette; right-pointing next chevron. Each first- and second-row sprite is a single simple glyph, no backing panel, thick edges, polished aged brass with warm cream highlights, chunky pixel art legible at small size. Row 3 left to right: a square dark parchment settings panel with restrained squared brass trim; a somewhat wider dark carved wooden UI window with brass corners; a small slim dark umber tooltip bar with a light narrow brass border. All 3 have absolutely plain interiors for separately overlaid text and controls. No words or simulated writing anywhere. Fully transparent canvas outside sprites, no checkerboard drawn, no preview canvas textures, colors only within sprites, no illustrative scenes. Original art, no trademarks, crisp simple geometry in authentic low-res pixel-art style.

### 主菜单背景

透明画布：否

Use case: stylized-concept. A landscape 16:9 game title screen background, as an original full-bleed pixel-art painting for the historical 2D tower defense game '烽火守望' (Beacon Watch), fictionalized defense of Ming Dynasty Yongchang coastal fortress near Wenzhou. No text or UI. 16-bit Chinese coastal atmosphere, graceful layers of dark indigo and pine-green mountains, low fog over a muted steel teal sheltered tidal bay, rugged shoreline, subtle texture made with deliberately placed medium square pixels. A walled Ming defense fort with restrained Chinese timber roof, squared gray stone battlements and wooden gates sits on the lower right headland, one orange beacon smoke and warm glow. Landscape camera slightly elevated, cool dusk with an earthy ochre horizon. Composition: keep upper middle and center-left dark and low-detail for large Chinese title, and lower center relatively open for menu buttons, maintain landscape with no frames. Distinct quiet storm tension, readable silhouette, grounded maritime setting, no modern elements, figures, ships necessary, no lettering, no logos, no watermarks, no gradients or airbrushed finish. Wide panoramic game background.

### 标题字标

透明画布：是

Use case: logo-brand. Generate only one transparent title wordmark for original Ming dynasty coastal-defense pixel-art game. Exact verbatim legible simplified Chinese text: 烽火守望. Four Chinese characters in one centered horizontal row, equal visual heights. 烽 火 守 望, drawn in dignified bold traditional Chinese brush-calligraphy with a hand-pixeled finish and restrained burnt gold/amber highlights over antique dark-umber edges. Authentic correct strokes; all four distinct and instantly readable, slightly worn but clean at screen size. Wide 3:1 artwork with generous transparent breathing space around ink, with no added shapes, no background, plaque, punctuation, English, inscription, stamps, logo marks or flourishes outside the main Chinese wordmark, no cast shadow haze, true transparent alpha outside characters.

