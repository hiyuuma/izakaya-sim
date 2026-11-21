# Phase 2.5 G1アート試作レポート

組み込み imagegen で生成した原画3点を収録した。人物のプレビューはシート全体を縦横比を保って幅128 pxに縮小し、補間には最近傍法を使った。

| 試作 | 原画 | プレビュー |
| --- | --- | --- |
| 店員（ホール） | [staff_hall.png](../assets/trial/staff_hall.png)（2172 × 724 px） | [幅128 px](../assets/trial/preview/staff_hall.png) |
| 客（サラリーマン） | [customer_salaryman.png](../assets/trial/customer_salaryman.png)（2172 × 724 px） | [幅128 px](../assets/trial/preview/customer_salaryman.png) |
| 店内 | [interior_base.png](../assets/trial/interior_base.png)（1536 × 1024 px） | — |

## 所感

- **店員**。正面・右横・背面・歩行の4ポーズで、紺の法被と白い前掛け、ねじり鉢巻きの組み合わせを確認できる。縮小しても白い前掛けが目立ち、歩行ポーズでは手足の振りが読める。量産時は鉢巻きの結び目の位置を向きごとに揃え、32 × 44 px前後のセルに収めて接地位置を揃える。
- **客**。緩めた赤いネクタイと茶色の鞄が目印になる。縮小しても鞄の形が残り、店員と見分けられる。右向きの歩行2枚は足の開き方が近い。量産時は左右の足の接地と腕の振りの差を明確にする。
- **店内**。木のカウンターに6席が並び、焼き台と鍋から立つ煙や湯気で、無人でも営業中の雰囲気が出ている。赤提灯と暖簾が入口の目印になり、カウンターとテーブルの間には通路が見える。量産時は床と家具を64 × 32 pxのタイルに合わせ、暖簾や家具の手前を通る人物との重なりを扱えるように部品を分ける。煙と湯気も別の素材にして動かす。

G1の見た目を判断する材料として、制服とスーツの見分けやすさ、提灯と焼き台で作る店内の雰囲気をそのまま評価できる。共通の色見本は生成時に指定した。量産用の減色では共有パレットを確定し、ドットの粒度と輪郭を揃える。人物のマゼンタ背景には色むらがあるため、切り抜き後に輪郭を確認する。歩行素材は4方向各4フレームを揃える。

## 使用したプロンプト全文

### 店員（ホール）

```text
Use case: stylized-concept
Asset type: original pixel-art sprite sheet for a Japanese izakaya management game.
Draw one adult hall attendant in four isolated full-body poses in a single horizontal row: front idle, right-facing profile idle, back idle, and a right-facing walking stride with clearly separated feet and swinging arms. Identical adult character, outfit, scale and two-head-tall chibi proportions in every pose. Dark navy happi coat, white waist apron visible from the front and tied at the back, twisted white hachimaki, dark trousers and shoes. Use a sprite footprint approximately 32 by 44 logical pixels per pose; enlarge with hard nearest-neighbor pixel edges. Align the feet and allow generous equal gaps. Use the following shared warm izakaya palette as a guide: ink #211D27, navy #293B58, muted blue #485F79, warm white #F5E6C9, skin #DA9B68, dark wood #53322C, wood #935638, amber #EAB064, lantern red #B84737. Flat pure magenta #FF00FF background edge to edge, no shadows outside the character, no labels, no guides, no gradients, no antialiasing. Clear clustered pixels, readable silhouette, wide canvas.
```

### 客（サラリーマン）

```text
Use case: stylized-concept
Asset type: original pixel-art sprite sheet for a Japanese izakaya management game.
Draw one adult Japanese salaryman customer in three isolated full-body poses in a single horizontal row: front idle, right-facing walking contact pose with the near foot forward, and right-facing walking contact pose with the far foot forward. Identical adult character, outfit, scale and two-head-tall chibi proportions in every pose. Charcoal suit, white shirt, loosened muted red necktie, brown work briefcase held consistently in the same hand. Use a sprite footprint approximately 32 by 44 logical pixels per pose; enlarge with hard nearest-neighbor pixel edges. Align the feet and allow generous equal gaps. Use the following shared warm izakaya palette as a guide: ink #211D27, navy #293B58, muted blue #485F79, warm white #F5E6C9, skin #DA9B68, dark wood #53322C, wood #935638, amber #EAB064, lantern red #B84737. Flat pure magenta #FF00FF background edge to edge, no shadows outside the character, no labels, no guides, no gradients, no antialiasing. Clear clustered pixels, readable silhouette, wide canvas.
```

### 店内

```text
Use case: stylized-concept
Asset type: original one-screen pixel-art environment concept for a Japanese izakaya management game.
A coherent orthographic isometric quarter-view cutaway of a cozy Japanese izakaya at night, with an open front and a timber plank floor. Show a straight wooden counter with exactly six clearly separated stools on its customer side. Behind the counter show an open kitchen and a visible yakitori grill, with a little stepped pixel smoke from the grill and steam from cookware. Show table seating and open walkable floor to the side, red paper lanterns, and a noren at the entrance. The warm amber light and red lanterns give the room a lively feeling even while it is empty. No people, human silhouettes, text, logos or UI. Keep foreground access clear so 32 by 44 logical pixel characters could be composited on the floor at the scale of a 64 by 32 isometric tile. Use the following shared warm izakaya palette as a guide: ink #211D27, navy #293B58, muted blue #485F79, warm white #F5E6C9, skin #DA9B68, dark wood #53322C, wood #935638, amber #EAB064, lantern red #B84737. Clean stepped edges and readable pixel clusters, minimal dithering, no smooth gradients or photographic effects. Entire room visible with margins on a dark plain backdrop, wide canvas.
```
