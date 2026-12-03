-- scripts/data/TutorialScript.lua
-- 第一关之前的固定教学关卡脚本与步骤定义：
--   · 3 把完全固定的抛掷配置（精确人头牌、精确骰面点数、精确硬币正反），逐层教学卡池、骰子抽数、组合与硬币
--   · 气泡对话文案 + 可视化小图例 + 高亮交互区域锁定

local TutorialScript = {}

TutorialScript.WAVE_ENEMIES = { "slime", "slime", "slime", "slime" }

TutorialScript.STEPS = {
    [1] = {
        mode = "wait_throw",
        target = "tray_and_throw",
        bubblePos = "top_of_tray",
        title = "教学 1/4 · 牌进卡池，骰子定抽数",
        text = "点高亮的【牌桌】或【抓一把】！J 牌把「红锋罗兰」放进卡池，骰子决定抽几次，铜钱正面 +3 金。",
        visual = {
            { kind = "card", rank = "J", suit = "S", label = "J·进卡池" },
            { kind = "die", val = 6, label = "骰子+1抽" },
            { kind = "coin", coinType = "copper", label = "铜钱+3金" },
        },
        hand = {
            { kind = "card", rank = "J", suit = "S" },
            { kind = "die", type = "normal" },
            { kind = "coin", type = "copper" },
        },
        rigDice = { [2] = 6 },
        coinHeads = { [3] = true },
    },
    [2] = {
        mode = "explain",
        target = "battle",
        bubblePos = "bottom_of_battle",
        title = "牌定谁 · 骰定抽几次 · 币定花样",
        text = "每把保底抽 1 次，抓到骰子再 +1，一共抽 2 次：老虎机从卡池里抽出 2 名红锋罗兰；【铜钱正面】再 +3 金币！",
        nextText = "懂了，看下一种组合 →",
    },
    [3] = {
        mode = "wait_throw",
        target = "tray_and_throw",
        bubblePos = "top_of_tray",
        title = "教学 2/4 · 骰子对子多抽 2 次",
        text = "再点【抓一把】！两颗【4 点骰】凑成「对子」：保底 1 + 对子 2 = 抽 3 次！",
        visual = {
            { kind = "card", rank = "J", suit = "H", label = "两张J" },
            { kind = "combo", key = "pair", label = "对子 +2抽" },
        },
        hand = {
            { kind = "card", rank = "J", suit = "H" },
            { kind = "card", rank = "J", suit = "D" },
            { kind = "die", type = "normal" },
            { kind = "die", type = "normal" },
        },
        rigDice = { [3] = 4, [4] = 4 },
        coinHeads = {},
    },
    [4] = {
        mode = "explain",
        target = "battle",
        bubblePos = "bottom_of_battle",
        title = "对子多抽！同星三个自动合成",
        text = "抽 3 次又来 3 名红锋罗兰；场上同兵种同星的棋子凑满 3 个，自动合成 2★！",
        nextText = "继续，试最后一招 →",
    },
    [5] = {
        mode = "wait_throw",
        target = "tray_and_throw",
        bubblePos = "top_of_tray",
        title = "教学 3/4 · 豹子 + 幸运币",
        text = "最后一把！三颗【6 点】是「豹子」多抽 4 次，【幸运币】正面再多抽 2 次！",
        visual = {
            { kind = "combo", key = "leopard", label = "豹子 +4抽" },
            { kind = "coin", coinType = "lucky", label = "幸运币多抽2" },
        },
        hand = {
            { kind = "card", rank = "Q", suit = "C" },
            { kind = "die", type = "normal" },
            { kind = "die", type = "normal" },
            { kind = "die", type = "normal" },
            { kind = "coin", type = "lucky" },
        },
        rigDice = { [2] = 6, [3] = 6, [4] = 6 },
        coinHeads = { [5] = true },
    },
    [6] = {
        mode = "wait_battle",
        target = "throw_btn",
        bubblePos = "top_of_tray",
        title = "教学 4/4 · 星纱薇拉集结，点此开战！",
        text = "保底 1 + 豹子 4 = 抽 5 次，幸运币再 +2，一共 7 名星纱薇拉并自动合成 2★！点击高亮的【开战】！",
    },
    [7] = {
        mode = "battle_watch",
        target = nil,
        bubblePos = "top_hud",
        title = "自动战斗演练中",
        text = "前排红锋罗兰抗伤、后排星纱薇拉群法会自动击败来袭敌军！等待敌军全灭即可完成教学。",
    },
    [8] = {
        mode = "complete",
        target = nil,
        bubblePos = "center",
        title = "教学通关！正式冒险开启",
        text = "你已掌握全部核心法则！随时可在右上角【设置 → 图文教程】查看全部点数与组合图解。收下 10 枚幸运徽章开启第 1 关！",
        nextText = "进入第 1 关 →",
    },
}

function TutorialScript.GetStep(n)
    return TutorialScript.STEPS[n]
end

return TutorialScript
