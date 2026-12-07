# 骰子骑士 · 游戏方案（GDD v0.4 · 玩法 v3：卡池 + 老虎机抽签）

> ⚠️ 本文档停留在 v0.4，规则和数值已经过时（现行 v14）。当前状态、已知问题和排查工具（机器人模拟器、复现脚本）见 [REVIEW_2026-12-07.md](REVIEW_2026-12-07.md)。

> 手机竖屏 · UrhoX / Lua 5.4 · 运气博弈 + 轻决策自走棋
> 一句话：**抓一把往桌上丢——牌组成卡池（召唤谁），骰子决定抽几次，硬币最后加花样。**

参考：《转运军团 Slotbound》（随机召唤 → 吸收合成 → 审判波）、《Luck be a Landlord》（往袋子里加东西来构筑概率）、《Balatro》（扑克牌型 + 逐步结算演出）、自走棋（三合一升星）。

![抛掷过程](art/throw_sequence.png)

---

## 1. 核心循环

```
┌ 备战（prep）────────────────────────────────┐
│  点牌桌 / 主按钮「抓一把」×1                │
│  → 从袋子随机抓 5 件丢到桌上（真物理）       │
│  → 结算弹窗：卡池 → 骰子算抽数 → 老虎机抽签 │
│    → 硬币加成 → 棋子逐个入场，三合一升星    │
│  （可花金币「加注」多抓一把）                │
└──────────────┬──────────────────────────────┘
               ▼ 抓完自动开战（1.6 秒）或点「开战」
┌ 战斗（battle）全自动：厄运军自上而下进攻城墙 ┐
└──────────────┬──────────────────────────────┘
               ▼ 清场
┌ 进货（reward）三选一：往袋子加牌/骰/币，或升级 ┐
└──────────────┴─→ 下一波备战 … 第 5、10 波 Boss，打完 10 波通关
```

- **玩家决策极少**：丢的时候 0 决策（点一下）；唯一可选的是「加注」；两波之间做一次三选一。
- **每波只抓一把**（2026-12-02 调整，原为 3 把）：抽数、硬币、增援价格等单把规则都不变，只是每波机会从 3 次变成 1 次；新手教学关仍按原来的三把固定脚本演示。
- **一局约 6~7 分钟**（10 波，每波约 40 秒）；每波都是天然的中断点。

---

## 2. 桌上的三类东西（玩法 v3）

**原则：三类东西各管一件事，边界不交叉。**

| | 回答的问题 | 只影响 |
|---|---|---|
| **牌** | 可能召唤谁 | 卡池（兵种 + 属性） |
| **骰子** | 抽几次 | 抽数 |
| **硬币** | 额外花样 | 正反面写什么就是什么（最后修正） |

**抓一把的成分完全随机**：可能一张牌都没有，也可能一颗骰子都没有。往袋子里加什么、删什么，决定了以后每一把的成分概率，这就是构筑的核心。

### 2.1 人头牌 = 卡池
- 每张人头牌往卡池放 **1 支签**：点数 = 兵种（J 剑卫、Q 女巫、K 骑士、A 神射手），花色 = 抽出来的这个兵带的属性。
- 同点数的牌越多，这种兵越容易被抽到（两张 J 一张 Q → 剑卫约 2/3）。
- **大王** = 万能签：变成池里数量最多的点数。
- **一张牌都没抓到 → 本把无法召唤**（骰子再好也没用）。
- **骷髅诅咒牌**不进卡池，城墙 −1。
- 牌本身不给星级。星级只靠场上「同兵种同星 3 个自动合成」。

| 花色 | 名称 | 效果 |
|---|---|---|
| ♠ | 锋刃 | 攻击 +25% |
| ♥ | 圣心 | 每秒回血 4% |
| ♣ | 毒藤 | 攻击附毒（额外 50% 伤害，2 秒） |
| ♦ | 金钻 | 击杀额外 +1 金 |

### 2.2 骰子 = 抽几次
**抽数 = 保底 1 次 + 骰子奖励**。没抓到骰子就只有保底 1 次。点数只用来凑组合，不再算点数和。

骰子奖励按「同点成组」和「连号」两条线计算，**两者都算、可以叠加**：
- **同点成组**：每一组都算。两对 = 2 组对子 = +4。
- **连号**：只算最长的一段。
- 有骰子但什么组合都没有 = 散骰 +1。

| 组合 | 奖励 | 3 颗骰 | 4 颗骰 | 5 颗骰 | 6 颗骰 |
|---|---|---|---|---|---|
| 散骰 | +1 | 44.4% | 11.1% | — | — |
| 对子（每组） | +2 | 41.7% | 62.5% | 73.3% | 78.1% |
| 顺子（3 连） | +3 | 11.1% | 27.8% | 44.8% | 59.4% |
| 豹子（3 同） | +4 | 2.8% | 9.7% | 21.3% | 36.7% |
| 四连顺 | +5 | — | 5.6% | 15.4% | 27.0% |
| 五连顺 | +9 | — | — | 3.1% | 9.3% |
| 四条（4 同） | +10 | — | 0.5% | 2.0% | 5.2% |
| 大顺（1~6） | +14 | — | — | — | 1.5% |
| 五条（5 同） | +16 | — | — | 0.1% | 0.4% |
| 六条（6 同） | +25 | — | — | — | <0.1% |

> 表中百分比是「至少出现一次」的精确概率。奖励按稀有度排梯度。例外是两对（+4）与豹子（+4）同值：4 颗骰时两对更难（6.9% vs 9.7%），5 颗骰时反过来（23.1% vs 21.3%），所以取同值作为折中。

**举例**：`3-4-5-5` = 顺子 +3 + 对子 +2 → 抽 1+5 = **6 次**；`2-2-5-5` = 两对 → 抽 **5 次**；`6-6-6-6` = 四条 → 抽 **11 次**。

**特殊骰**：
- 灌铅骰只出 4~6，更容易凑对子和豹子。
- 黄金骰的点数同时变金币，也参与凑组合。
- 厄运黑骰不参与组合，点数增强敌人（每点 +3%）。

### 2.3 硬币 = 最后修正
先确定抓到了什么币，再看正反面。改变召唤清单的硬币按固定顺序生效：**幸运币（多抽） → 复制币 → 命运币（×2 / ×0.5） → 皇冠币（升星）**。

| 硬币 | 正面 | 反面 |
|---|---|---|
| 铜钱 | +3 金 | 无 |
| 幸运币 | 多抽 2 次 | 转运槽 +1 |
| 命运币 | 召唤数 ×2 | 召唤数 ×0.5（向上取整，至少 1） |
| 复制币 | 召唤最多的兵种再来一份 | 无 |
| 双头鹰 | +5 金 | +5 金 |
| 狂战币 | 本波攻速 +30% | 城墙 −1 |
| 圣盾币 | 城墙 +2，全军护盾 | 城墙 +1 |
| 雷鸣币 | 开战降天雷 | 本波攻速 +15% |
| 皇冠币 | 召唤最多的兵种中 1 个 +1★ | +4 金 |

### 2.4 每把结算弹窗（= 结算顺序）
弹窗盖在战场区域上，牌桌留在下面可见，**点任意处跳过**直接召唤。自动模式下播放速度 ×1.6。

| 步骤 | 牌桌联动 | 弹窗内容 |
|---|---|---|
| ① 卡池 | 牌依次亮起（诅咒牌亮红） | 每张牌对应的召唤物图标依次弹出 |
| ② 骰子 | 骰子依次亮起 | 骰面点数，然后是奖励明细：`保底 1 + 对子 +2 + 顺子 +3 = 抽 ×6` |
| ③ 抽取 | — | 老虎机（跑马灯、拉杆），滚轮在卡池召唤物间转动，每停一次结果栏落下一个召唤物 |
| ④ 硬币 | 硬币依次亮起 | 每枚硬币翻出加成，结果栏里新增（发光）/ 划掉 / 升星 |
| ⑤ 召唤 | 牌飞向战场 | 缎带「召唤 ×N！」，棋子每 0.07 秒一个入场 |

**举例**：抓到 [J♠] [J♥] [Q♣] [骰 4] [骰 4] [骰 5] [幸运币·正面]
→ 卡池：剑卫 ×2、女巫 ×1
→ 骰子：保底 1 + 对子 +2 = 抽 3 次（4-4-5 只有对子，没有 3 连号）
→ 老虎机抽 3 次（约 2 剑卫 1 女巫）
→ 幸运币正面再抽 2 次 → 共 5 个兵，场上剑卫凑满 3 个合成 2★

---

## 3. 成长与构筑（袋子）
- **初始袋子**：J♠ J♥ Q♣ K♦ A♠ + 3 颗骰子 + 铜钱 + 幸运币（共 10 件）；每次抓 5 件，成分完全随机。
- **进货三选一**（每波后）：加牌（J/Q/K/A/大王，花色随机）、加骰（普通 / 灌铅 / 黄金）、加硬币、大手（每把多抓 1，上限 7）、加固城墙；也可以从袋子里删东西。
- **构筑取舍**：骰子多 → 抽数多、更容易出豹子；牌多 → 不容易抓空，兵种更杂；同点牌多 → 兵种更集中、更容易三合一。
- **场上棋子**：前后排各 6 格；3 个同种同星自动合成高一星（最高 3★）；满员时多出来的兵折算 5 金。每波结束全员复活。
- **转运保底**：连续 3 把只召唤 0~1 个兵 → 下一把骰子全部落成 6（左上角三片四叶草就是转运槽）。
- **增援**：花金币本波多抓一把（6 金起，每次 +4，下一波重置）。

### 后续版本（本 Demo 未做）
1. **审判 / 厄运筹码**：Boss 往袋子里塞诅咒物（骷髅牌：召唤 0 个并扣城墙；黑骰：点数归给敌人）。玩家可用金币「净化」。
2. **删除**：进货时可选「从袋子删一件」（精简袋子提高好东西概率）。
3. **局外**：硬币图鉴 / 解锁新硬币进入奖池；兵种皮肤。
4. **自动模式**：一键自动抓 + 自动开战（挂机向玩家）。
5. 存档 / 设置 / 音频（按团队通用规范：30 秒本地 + 120 秒云端自动存档、云读取失败防覆盖弹窗、独立音乐音效开关）。

---

## 4. 战斗
- 敌人自上而下推进；地面敌人锁定前排（骑士嘲讽优先），前排全倒找后排，都没有就撞城墙；飞行敌人（噩梦蝠）无视阻挡。
- 敌人：厄运史莱姆、骷髅兵、噩梦蝠、Boss「厄运骰魔」（一颗长着独眼的黑骰子）。
- 难度（`Config.lua`）：每波 HP ×1.36、攻击 ×1.20；`tests/test_balance.lua` 60 局随机自动玩通关率约 43%。HP 增长在 1.32～1.36 之间存在明显断崖（90% → 43%），微调时建议每次只动 0.01。**数值需要真机调手感。** 通关率是按「每波三把」量的；2026-12-02 起正式关卡每波只抓一把，尚未按新规则重新标定。

---

## 5. 美术定调（Style Bible「桌游奇幻 · 转运」）

| 项 | 规范 |
|---|---|
| 主题 | 转运金（好运/奖励）vs 厄运紫（敌人/诅咒） |
| 我方 | 涂装木棋子 / 锡兵：黄铜底座 + 兵种色身体 + 奶油色圆脸，Q 版 2.5 头身；底座前沿有花色徽记 |
| 兵种色 | 剑卫红 `#D6463C` · 神射手绿 `#40A050` · 骑士蓝 `#3E70CE` · 女巫青 `#20A2B0` |
| 敌方 | 紫黑色系、发光紫眼；Boss 为独眼黑骰 |
| 战场单位 | **我方与敌人都是卡牌**：形象画在封面的透明镂空里，封面为手绘贴图（我方 `battle/card_frame_ally.png` 黄铜卷草四叶草，敌方 `battle/card_frame_enemy.png` 黑铁荆棘骷髅）。整张卡牌一起动：近战前扑、远程后坐、受击抖动闪白，倒下时翻成牌背；花色徽记嵌在左下角圆章，星级压在顶边 |
| 战场 | 棋盘格草地（摊开的桌游地图），顶部厄运紫雾，底部石砌城墙 + 金色四叶草旗 |
| 牌桌 | **纯俯视、铺满整个投掷区**：木框 + 黄铜包边与角钉 + 墨绿毡布 + 四叶草水印 |
| 骰子 | 象牙白圆角骰，**中式点色：1 点、4 点为红色** |
| 扑克 | 象牙牌面、中央画兵种徽记（看牌就知道召唤谁）；牌背酒红 + 金色四叶草 |
| 硬币 | 各类型有主色与正面图案（铜钱方孔、四叶草、骰点、王冠、闪电），反面为同心圆 |
| 描边 / 光 | 统一深棕墨色描边；光源固定左上，阴影落右下 |
| 遮罩 | 弹窗遮罩 Alpha 120（≈47%），下层战场清晰可见 |

### 5.1 抛掷的立体感（已在 Demo 实现，见 `Tray.lua` / `TableArt.lua`）
1. **真物理**：物体有高度 z；重力 980；落桌弹跳（骰 0.42 / 币 0.3 / 牌 0.12 恢复系数）；撞击损失 26% 水平速度；地面滑动/滚动摩擦（骰 5 / 币 6 / 牌 8）；三面挡板反弹。
2. **骰子是真 3D 立方体**：3×3 旋转矩阵 + 角速度；落地后滚动不打滑（ω = ẑ×v / h）；慢下来后自动「躺平」到最近的面；每个可见面按法线明暗不同。
3. **牌在空中翻面**（能看到牌背）、落地「啪」地翻到正面；**硬币高速自旋**，落地后像陀螺一样摆动直到停稳。
4. **纯俯视相机**：相机在桌面正上方，桌面铺满投掷区；物体离桌面越高画面上越大（f = CAM/(CAM−z)，CAM=520），出手时从屏幕下方外侧「飞进来」。每个面用仿射变换贴图，翻转/倾斜时点数和牌面跟着变形。
5. **高度感**：越高落影越大越淡、越往右下偏离本体；高速飞行时有拖尾；出手有挥动弧光；落桌扬起毡毛尘。
6. **结算横幅**显示在战场中部（备战时那里是空的），不遮挡牌桌。
7. 节奏：出手到全部停下约 **1.3~2.0 秒**（牌最快、骰子最慢），最长 4 秒强制落定。

> 替换为正式贴图时：保持配色、比例、光源方向与俯视相机参数，物理与演出时间轴无需改动。贴图提示词见第 10 节。

![抛掷画面](art/screen_toss.png) ![军团集结](art/screen_legion.png) ![Boss 战](art/screen_battle_boss.png)

视频：[`docs/art/throw.mp4`](art/throw.mp4)

---

## 6. 界面布局（竖屏 390×844 基准，360×667 可用）
```
┌ HUD 44：[旗]波次 [心]城墙 [币]金币 ··· 右侧 110 留给平台胶囊 ┐
│ 战场 flexGrow=1                                                │
├ 底部操作区（拇指热区）────────────────────────────────────────┤
│ 牌桌 236（纯俯视、铺满，点击即抓一把）                         │
│ [组合] [加注·6] [   抓一把   / 开战 / 战斗中   ]  次左主右     │
└────────────────────────────────────────────────────────────────┘
浮层：进货三选一（网格 + 固定高度详情）/ 组合表（3×3 网格 + 固定详情，× 关闭）/ 结算
```

---

## 7. 代码结构
| 文件 | 职责 |
|---|---|
| `scripts/main.lua` | 入口：UI.Init → Game.Init → Screens.Build → Update |
| `scripts/game/Config.lua` | **全部数值、文案、调色板**（改平衡只改这里） |
| `scripts/game/Tray.lua` | 牌桌伪 3D 物理、纯俯视投影（`Tray.Project` / `Tray.SetAspect`）（纯逻辑） |
| `scripts/game/RevealView.lua` | 每把结算弹窗：卡池 → 骰子抽数 → 老虎机 → 硬币 → 召唤 |
| `scripts/game/Combo.lua` | 抓一把 + 结算规则（纯逻辑） |
| `scripts/game/Battle.lua` | 战场模拟、召唤/合成、花色效果、特效池 |
| `scripts/game/Game.lua` | 状态机、结算时间轴、召唤队列、进货 |
| `scripts/game/Art.lua` | 棋子 / 敌人 / 图标 / 战场 / 横幅（NanoVG 程序化） |
| `scripts/game/TableArt.lua` | 牌桌、3D 骰子、牌、硬币、落影、拖尾 |
| `scripts/game/Views.lua` | 自定义控件（BattleView / TrayView / Icon / ComboGlyph） |
| `scripts/game/Screens.lua` | UI 树（只建一次，脏标记刷新） |
| `tests/` | 纯 Lua 测试：规则、物理、无头整局、严格 NanoVG 渲染冒烟 |
| `preview/` | 离线美术预览：wasmoon 跑真实 Lua → Canvas 回放 → PNG/MP4 |

运行测试：
```bash
lua5.4 tests/test_logic.lua && lua5.4 tests/test_render.lua
```
重新生成预览图 / 视频：
```bash
cd preview && npm install && cd .. && node preview/render.js
```

---

## 8. 已知事项 / 待确认
1. 预览图的 HUD 文字与按钮是浏览器近似绘制；骰子/牌/币/棋子/战场是游戏 Lua 代码的真实绘制结果。
2. 未在 UrhoX 真机运行过。依赖的 API：`UI.Widget:Extend`、`nvgTransform`、`nvgScissor`、`nvgGlobalAlpha`、`Label:SetFontColor`。如果真机报错，先查这几个。
3. 音效、存档、设置、新手引导尚未实现（见 3「后续版本」）。

---

## 9. 下一步：界面优化（交给接手 AI 的第一步）

当前 Demo 全部是 NanoVG 程序化绘制，**质感不达标，必须换成贴图**。接手 AI 第一步按顺序做：

1. **出图**：按第 10 节的提示词生成 9 张合图 + 2 张单图，按「格位 ↔ 文件名」表等分裁切、去白底、裁边、缩放到目标尺寸，放进 `assets/image/...`。
2. **替换绘制函数**（物理、结算时间轴、布局都不用改，只换「画什么」）：

| 现在的程序化函数 | 换成 | 做法 |
|---|---|---|
| `TableArt.DrawTable` | `table/table_bg.png` | 整张铺满投掷区（宽高比不一致时按九宫格拉伸木框，中间毡布拉伸） |
| `TableArt.DrawDie`（每个可见面） | `table/die_1~6.png` | 在现有仿射变换下用 `nvgImagePattern(nvg, -h, -h, 2h, 2h, 0, img, 1)` 填充圆角矩形；再叠一层 `nvgRGBA(0,0,0, (1-light)×150)` 做侧面明暗 |
| `TableArt.DrawCard` 正面 / 背面 | `table/card_J/Q/K/A/joker.png`、`table/card_back.png` | 同上贴满 `[-a,a]×[-b,b]`；角标点数仍用代码写字，花色用 `suit_*.png` |
| `TableArt.DrawCoin` 正面 / 反面 | `table/coin_<类型>_h.png` / `_t.png` | 同上贴满圆；币边厚度仍用代码画深色圆 |
| `Art.DrawUnit` | `unit/unit_<兵种>.png`，3★ 用 `_awaken.png`，666 神兵用 `unit_divine.png` | 以底座中心为锚点画图；星级、花色徽记、血条、受击闪白仍用代码 |
| `Art.DrawEnemy` | `enemy/enemy_<种类>.png` | 同上；受击时缩放弹一下 |
| `Art.DrawField` | `battle/battlefield_bg.png` | `cover` 铺满战场；进度条、迷雾动画可保留 |
| `Views.Icon` / HUD | `icon/icon_*.png` | 按 `props.kind` 取图 |
| 按钮 / 弹窗 / 网格格子 / 横幅 | `ui/ui_*.png` | UI 控件用 `backgroundImage` + `backgroundFit = "sliced"` + `backgroundSlice`；横幅在 `Art.Banner` 里用图片替换缎带 |

3. **图片加载**（只加载一次并缓存，`Render` 里不要重复创建）：
```lua
local imgCache = {}
local function Img(nvg, path)            -- path 例："image/table/die_1.png"
    local id = imgCache[path]
    if not id then
        id = nvgCreateImage(nvg, path, 0)
        imgCache[path] = id
        print("[Img] load", path, id)
    end
    return id
end
-- 用法：nvgBeginPath(nvg); nvgRoundedRect(nvg, x, y, w, h, r)
--       nvgFillPaint(nvg, nvgImagePattern(nvg, x, y, w, h, 0, Img(nvg, path), alpha)); nvgFill(nvg)
```
   `nvgCreateImage` / `nvgImagePattern` 按 NanoVG C API 的签名调用；接入前先在 UrhoX 文档或示例里确认一次。

4. **保持不变**：
   - 牌桌是**纯俯视**并铺满投掷区，不要改回侧斜视角。
   - 光源在左上，影子落右下。
   - 竖屏布局和 B1–B6 防裁剪规范不变。
   - 特效（发光、结算弹窗动画、粒子、拖尾）继续用代码画，不出图。

5. **预览工具**：`preview/` 回放器目前不支持图片指令。如果要继续用它截图，需要在 `preview/recorder.lua` 和 `preview/replay.html` 里补上 `nvgCreateImage` 和 `nvgImagePattern`。

---

## 10. 贴图提示词（替换程序化美术）

### 10.0 Style Bible（所有提示词共用，必须原样带上）

**画风**：精致手游资源，风格化手绘 3D 渲染质感；Q 版圆润比例；光源固定在左上，配柔和环境光遮蔽；统一深棕描边；饱和度高但协调。主题是「桌游奇幻 · 转运金 vs 厄运紫」。

**调色**：

| 用途 | 色值 |
|---|---|
| 转运金 / 黄铜 | `#FFCC40` / `#E4B85C` |
| 象牙 | `#FAF3E2` |
| 毡布绿 | `#1E7054` → `#0C3A2E` |
| 胡桃木 | `#965E34` / `#52301C` |
| 厄运紫 | `#7040A8` / `#2C1A4A` |
| 剑卫红 | `#D6463C` |
| 神射手绿 | `#40A050` |
| 骑士蓝 | `#3E70CE` |
| 女巫青 | `#20A2B0` |
| 描边 | `#2E1E16` |

**机位**：
- 牌桌上的东西（骰面、扑克、硬币、桌面）一律**正俯视**（90° 垂直向下，无透视）。
- 棋子和敌人用 **3/4 正面略俯视**（约 30°），站在圆形黄铜底座上，像涂装好的桌游模型。

英文 Style Bible（每条提示词开头粘贴）：
```
STYLE: polished premium mobile game asset, stylized hand-painted 3D render look, chunky cute proportions, soft key light from the top-left with gentle ambient occlusion, clean dark brown outline (#2E1E16), rich but harmonious saturation, tabletop fantasy theme "lucky gold vs doom purple". PALETTE: lucky gold #FFCC40, brass #E4B85C, ivory #FAF3E2, felt green #1E7054, walnut #965E34, doom purple #7040A8 and #2C1A4A, sword red #D6463C, archer green #40A050, knight blue #3E70CE, witch teal #20A2B0.
```

合图通用条款（每张合图提示词结尾粘贴，`{C}`、`{R}` 换成列数、行数）：
```
LAYOUT: one single sprite sheet, exactly {C} columns x {R} rows of equal square cells, filled strictly left-to-right, top-to-bottom in the order listed; each subject centered in its own cell, occupying about 72%-78% of the cell, with even white margins, never touching the cell edges, never overlapping or crossing into neighbouring cells. no grid lines, no dividing boxes, no borders, no frames around cells, pure flat solid white background (#FFFFFF), no drop shadow, no cast shadow, no text, no numbers, no letters, no watermark, no logo.
```

**切图流程**：
1. 按行列等分裁切。
2. 去掉白底，变成透明。
3. 裁到内容边界，四周留 4px 透明边。
4. 缩放到表里的目标尺寸（建议先出 2048×2048 或 2048×1365 的原图）。

**出图总量**：9 张合图（共 56 件），外加 2 张单图。特效不出图。

---

### 10.1 骰面（3×2，6 件）
**中文说明**：正俯视的 6 个骰面。象牙白圆角方块，边缘有柔和倒角；点数是凹进去的圆坑。采用中式点色：1 点是一个大的朱红点，4 点是四个朱红点，其余点都是墨黑色。

```
[STYLE ...] Six die faces for a dice game, each one a single square die face seen perfectly top-down: ivory (#FAF3E2) rounded-square tile with soft beveled edges and a subtle polished bone texture, round carved pips with slight inner depth. Chinese dice coloring: the pips of face 1 and face 4 are crimson red, all other pips are deep ink black.
Row 1: (1) face one - a single large crimson pip in the center; (2) face two - two black pips on the diagonal; (3) face three - three black pips on the diagonal.
Row 2: (4) face four - four crimson pips in the corners; (5) face five - four black corner pips plus one center pip; (6) face six - six black pips in two vertical columns.
[LAYOUT C=3 R=2]
```

| 格位 | 文件 | 目标尺寸 |
|---|---|---|
| 第 1 行第 1 格 | `assets/image/table/die_1.png` | 128×128 |
| 第 1 行第 2 格 | `assets/image/table/die_2.png` | 128×128 |
| 第 1 行第 3 格 | `assets/image/table/die_3.png` | 128×128 |
| 第 2 行第 1 格 | `assets/image/table/die_4.png` | 128×128 |
| 第 2 行第 2 格 | `assets/image/table/die_5.png` | 128×128 |
| 第 2 行第 3 格 | `assets/image/table/die_6.png` | 128×128 |

灌铅骰、黄金骰不单独出图，由代码在骰面上叠一层灰色或金色。

### 10.2 扑克牌面 + 牌背（3×2，6 件）
**中文说明**：正俯视的竖版扑克牌，比例 5:7。牌面是象牙卡纸，带细金色内框，中间画召唤兵种的 Q 版半身像。**左上角和右下角必须留空**，点数和花色由代码画上去。牌背是酒红底、金色花纹边框，中间一个四叶草徽记。

```
[STYLE ...] Six vertical playing cards (aspect ratio 5:7) lying flat, seen perfectly top-down, ivory card stock with rounded corners and a thin gold inner border; the central 60% of each card front shows a chibi bust portrait; the top-left and bottom-right corners of every card front must stay EMPTY and clean (rank and suit are added later by code).
Row 1: (1) "J" card - a brave young sword guard in red tunic (#D6463C) and steel helmet with red plume, holding a short sword; (2) "Q" card - a cute witch in a teal (#20A2B0) pointed hat holding a glowing staff orb; (3) "K" card - a sturdy knight in blue (#3E70CE) full helm holding a big heater shield with a white cross.
Row 2: (4) "A" card - a confident archer in a green (#40A050) hood drawing a longbow; (5) joker card - a mischievous lucky jester in gold and purple motley juggling a golden four-leaf clover, sparkles; (6) card back - wine red (#842430) back with ornate symmetric gold filigree border and a central golden four-leaf clover emblem.
[LAYOUT C=3 R=2]
```

| 格位 | 文件 | 目标尺寸 |
|---|---|---|
| 第 1 行第 1 格 | `assets/image/table/card_J.png` | 152×212 |
| 第 1 行第 2 格 | `assets/image/table/card_Q.png` | 152×212 |
| 第 1 行第 3 格 | `assets/image/table/card_K.png` | 152×212 |
| 第 2 行第 1 格 | `assets/image/table/card_A.png` | 152×212 |
| 第 2 行第 2 格 | `assets/image/table/card_joker.png` | 152×212 |
| 第 2 行第 3 格 | `assets/image/table/card_back.png` | 152×212 |

### 10.3 花色（2×2，4 件）
**中文说明**：搪瓷宝石质感的花色徽记，带黄铜细边。黑桃和梅花用墨黑配紫色高光，红心和方块用朱红。

```
[STYLE ...] Four playing-card suit symbols as glossy enamel gem-like emblems with a thin brass rim, front view, flat icon style.
Row 1: (1) spade - ink black (#282024) with a violet glossy highlight; (2) heart - crimson (#CE2C34) with a glossy highlight.
Row 2: (3) club - ink black (#282024) with a violet glossy highlight; (4) diamond - crimson (#CE2C34) faceted gem.
[LAYOUT C=2 R=2]
```

| 格位 | 文件 | 目标尺寸 |
|---|---|---|
| 第 1 行第 1 格 | `assets/image/table/suit_S.png` | 64×64 |
| 第 1 行第 2 格 | `assets/image/table/suit_H.png` | 64×64 |
| 第 2 行第 1 格 | `assets/image/table/suit_C.png` | 64×64 |
| 第 2 行第 2 格 | `assets/image/table/suit_D.png` | 64×64 |

### 10.4 硬币正面（3×2，6 件）
**中文说明**：正俯视的硬币正面，厚边、浮雕、金属反光。铜钱的方孔画成凹陷的深色金属，不要画成透明镂空，否则去白底时会出问题。

```
[STYLE ...] Six fantasy game coins, obverse side, each seen perfectly top-down as a perfect circle, thick raised rim, embossed relief, metallic shine.
Row 1: (1) ancient Chinese copper cash coin, bronze (#D6963C), square center hole rendered as a dark recessed metal square (not see-through), four embossed characters replaced by simple ornaments; (2) lucky coin - green enamel (#60C86E) with a raised golden four-leaf clover; (3) gambler coin - crimson enamel (#C83C46) with five white dice pips in a quincunx.
Row 2: (4) mirror coin - blue enamel (#7896E6) with two overlapping card silhouettes; (5) double-headed eagle coin - bright gold (#ECC85A) with an embossed double-headed eagle; (6) berserk coin - orange-red (#E66E28) with a flaming fist and a lightning bolt.
[LAYOUT C=3 R=2]
```

| 格位 | 文件 | 目标尺寸 |
|---|---|---|
| 第 1 行第 1 格 | `assets/image/table/coin_copper_h.png` | 96×96 |
| 第 1 行第 2 格 | `assets/image/table/coin_lucky_h.png` | 96×96 |
| 第 1 行第 3 格 | `assets/image/table/coin_gambler_h.png` | 96×96 |
| 第 2 行第 1 格 | `assets/image/table/coin_copy_h.png` | 96×96 |
| 第 2 行第 2 格 | `assets/image/table/coin_eagle_h.png` | 96×96 |
| 第 2 行第 3 格 | `assets/image/table/coin_berserk_h.png` | 96×96 |

### 10.5 硬币反面（3×2，6 件）
**中文说明**：和 10.4 一一对应的反面。图案更简洁：同心圆加一个小纹样，颜色比正面暗一档，让玩家一眼区分正反。

```
[STYLE ...] Six fantasy game coins, reverse side, each seen perfectly top-down, same metals and rims as their obverse but darker by one tone and with a simpler design of concentric rings and one small motif.
Row 1: (1) bronze copper cash reverse with a dark recessed square hole and wave pattern; (2) green lucky coin reverse with a small three-leaf sprout; (3) crimson gambler coin reverse with a single black pip.
Row 2: (4) blue mirror coin reverse with a simple mirror frame; (5) gold eagle coin reverse showing the same double-headed eagle (this coin has two identical faces); (6) orange berserk coin reverse with a cracked shield motif.
[LAYOUT C=3 R=2]
```

| 格位 | 文件 | 目标尺寸 |
|---|---|---|
| 第 1 行第 1 格 | `assets/image/table/coin_copper_t.png` | 96×96 |
| 第 1 行第 2 格 | `assets/image/table/coin_lucky_t.png` | 96×96 |
| 第 1 行第 3 格 | `assets/image/table/coin_gambler_t.png` | 96×96 |
| 第 2 行第 1 格 | `assets/image/table/coin_copy_t.png` | 96×96 |
| 第 2 行第 2 格 | `assets/image/table/coin_eagle_t.png` | 96×96 |
| 第 2 行第 3 格 | `assets/image/table/coin_berserk_t.png` | 96×96 |

### 10.6 我方棋子（3×3，9 件）
**中文说明**：涂装桌游模型风格，2.5 头身，奶油色圆脸，表情友好。每个棋子站在黄铜圆底座上，底座外圈是兵种色，面朝镜头，3/4 视角略俯视。觉醒版对应 3★：金色描边加披风，更华丽。

```
[STYLE ...] Nine chibi painted tabletop miniatures, 2.5-head proportions, cream round faces with friendly eyes, each standing on a round brass display base whose outer rim is painted in the unit color; 3/4 front view slightly from above (about 30 degrees), facing the camera, full body visible.
Row 1: (1) sword guard - red (#D6463C) tunic, steel helmet with red plume, short sword raised; (2) knight - blue (#3E70CE) armor and full helm, large heater shield with white cross; (3) witch - teal (#20A2B0) robe and pointed hat with a gold star, staff with a glowing orb.
Row 2: (4) archer - green (#40A050) hood and cloak, longbow; (5) awakened sword guard - same character upgraded with gold-trimmed armor, red cape and a glowing blade; (6) awakened knight - gold-trimmed blue armor, crested helm, glowing shield.
Row 3: (7) awakened witch - starry teal robe, floating spellbook and bright orb; (8) awakened archer - gold-trimmed hood, glowing golden bow; (9) divine archer - radiant golden hero archer with a halo and feathered wings, gold base.
[LAYOUT C=3 R=3]
```

| 格位 | 文件 | 目标尺寸 |
|---|---|---|
| 第 1 行第 1 格 | `assets/image/unit/unit_sword.png` | 160×160 |
| 第 1 行第 2 格 | `assets/image/unit/unit_shield.png` | 160×160 |
| 第 1 行第 3 格 | `assets/image/unit/unit_mage.png` | 160×160 |
| 第 2 行第 1 格 | `assets/image/unit/unit_bow.png` | 160×160 |
| 第 2 行第 2 格 | `assets/image/unit/unit_sword_awaken.png` | 160×160 |
| 第 2 行第 3 格 | `assets/image/unit/unit_shield_awaken.png` | 160×160 |
| 第 3 行第 1 格 | `assets/image/unit/unit_mage_awaken.png` | 160×160 |
| 第 3 行第 2 格 | `assets/image/unit/unit_bow_awaken.png` | 160×160 |
| 第 3 行第 3 格 | `assets/image/unit/unit_divine.png` | 160×160 |

### 10.7 厄运军（2×2，4 件）
**中文说明**：厄运紫色系，眼睛发紫光，要可爱又带点坏。Boss 厄运骰魔是一颗黑紫色的骰子，骰子上的「1 点」是一只大眼睛，头上长弯角，周身有紫色光雾。

```
[STYLE ...] Four cute-but-menacing "doom" enemies in a purple palette (#7040A8, #2C1A4A) with glowing violet eyes, 3/4 front view slightly from above, facing the camera.
Row 1: (1) doom slime - glossy purple jelly blob with angry eyebrows and a highlight; (2) skeleton soldier - small cute skeleton with a rusty sword and glowing purple eye sockets.
Row 2: (3) nightmare bat - purple-black bat with wings spread wide and red eyes; (4) boss "doom dice demon" - a large black-purple die with rounded edges, its single "one" pip is a giant bloodshot eye, curved dark horns, small purple pips glowing on the corners, swirling purple aura.
[LAYOUT C=2 R=2]
```

| 格位 | 文件 | 目标尺寸 |
|---|---|---|
| 第 1 行第 1 格 | `assets/image/enemy/enemy_slime.png` | 128×128 |
| 第 1 行第 2 格 | `assets/image/enemy/enemy_skeleton.png` | 128×128 |
| 第 2 行第 1 格 | `assets/image/enemy/enemy_bat.png` | 128×128 |
| 第 2 行第 2 格 | `assets/image/enemy/enemy_boss.png` | 256×256 |

### 10.8 通用图标（3×3，9 件）
```
[STYLE ...] Nine game UI icons, front view, bold readable silhouettes, glossy finish, thick clean outline.
Row 1: (1) purple wave pennant flag on a short pole; (2) red heart (wall health) with a small glossy highlight; (3) gold coin currency - ancient coin with a square recessed center.
Row 2: (4) four-leaf clover, bright green with a gold center (lucky meter, filled); (5) four-leaf clover outline only, pale grey translucent (lucky meter, empty); (6) golden crown with three points.
Row 3: (7) yellow lightning bolt; (8) close button - white X on a dark walnut round badge with brass rim; (9) single gold five-pointed star.
[LAYOUT C=3 R=3]
```

| 格位 | 文件 | 目标尺寸 |
|---|---|---|
| 第 1 行第 1 格 | `assets/image/icon/icon_flag.png` | 64×64 |
| 第 1 行第 2 格 | `assets/image/icon/icon_heart.png` | 64×64 |
| 第 1 行第 3 格 | `assets/image/icon/icon_coin.png` | 64×64 |
| 第 2 行第 1 格 | `assets/image/icon/icon_clover.png` | 64×64 |
| 第 2 行第 2 格 | `assets/image/icon/icon_clover_empty.png` | 64×64 |
| 第 2 行第 3 格 | `assets/image/icon/icon_crown.png` | 64×64 |
| 第 3 行第 1 格 | `assets/image/icon/icon_bolt.png` | 64×64 |
| 第 3 行第 2 格 | `assets/image/icon/icon_close.png` | 64×64 |
| 第 3 行第 3 格 | `assets/image/icon/icon_star.png` | 64×64 |

### 10.9 UI 皮肤（3×2，6 件，九宫格用）
**中文说明**：正面、平整、左右对称，中间留空。边缘要是匀直的，装饰只放在四个角上，这样九宫格拉伸不会变形。

```
[STYLE ...] Six empty mobile game UI frames for 9-slice scaling, front view, flat and symmetric, uniform straight edges, decorations only in the corners, completely empty centers.
Row 1: (1) primary button - rounded gold (#ECAC2C) capsule with a brass rim and a soft glossy top highlight; (2) secondary button - rounded walnut wood (#5C3E2E) rectangle with a thin brass rim; (3) dialog panel - dark walnut panel with brass corner fittings and a subtle inner bevel.
Row 2: (4) grid cell, idle - dark plum (#281C22) rounded square with a thin muted brass rim; (5) grid cell, selected - same rounded square with a bright glowing gold rim; (6) ribbon banner - gold satin ribbon with folded tails on both ends, empty center.
[LAYOUT C=3 R=2]
```

| 格位 | 文件 | 目标尺寸 | 九宫格切边 |
|---|---|---|---|
| 第 1 行第 1 格 | `assets/image/ui/ui_btn_primary.png` | 192×96 | 32 |
| 第 1 行第 2 格 | `assets/image/ui/ui_btn_secondary.png` | 192×96 | 32 |
| 第 1 行第 3 格 | `assets/image/ui/ui_panel.png` | 256×256 | 48 |
| 第 2 行第 1 格 | `assets/image/ui/ui_cell.png` | 128×128 | 24 |
| 第 2 行第 2 格 | `assets/image/ui/ui_cell_selected.png` | 128×128 | 24 |
| 第 2 行第 3 格 | `assets/image/ui/ui_ribbon.png` | 384×96 | 左右 72 |

### 10.10 单图：战场背景（竖版 4:5，1080×1350）
```
[STYLE ...] Perfectly top-down view of a fantasy tabletop game board used as a battlefield background, portrait 4:5. Soft green grass checkerboard tiles in two close greens (#7AAA5C and #70A054) with tiny white and yellow flowers and grass tufts scattered sparsely. The top 25% fades into swirling doom-purple fog (#2C1A4A to transparent) where enemies emerge. The bottom 8% is a grey stone castle wall seen from above with crenellations and two hanging gold banners bearing a four-leaf clover. The middle area stays open and uncluttered because units and enemies are drawn on top. No characters, no text, no UI.
```
文件：`assets/image/battle/battlefield_bg.png`，按 `cover` 方式铺满战场区域。

### 10.11 单图：投掷牌桌（16:10，1600×1000，纯俯视）
```
[STYLE ...] Perfectly top-down orthographic view of an empty dice-throwing table that fills the whole frame, 16:10. Deep green felt surface (#1E7054 in the center darkening to #0C3A2E at the edges) with subtle diamond stitching and a faint embossed four-leaf clover in the middle; framed by a polished walnut wood rim (about 3% of the width) with a brass edge trim and four brass corner studs; soft inner shadow along the rim. Completely empty: no dice, no cards, no coins, no text.
```
文件：`assets/image/table/table_bg.png`。九宫格切边 = 木框宽度（约 48px）。投掷区宽高比随机型变化，靠九宫格适配。

> 宣传素材（1:1 九宫格头像、16:9 宣传图、16:9 15 秒宣传视频）不在本次范围内，需要时按团队素材规范单独出。
