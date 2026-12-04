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
        title = "教学 1/4 · 牌定谁，骰点数定召几个",
        text = "点高亮的【牌桌】或【抓一把】！J 牌把「红锋罗兰」放进卡池，投出的 2 点骰直接召唤 2 名英雄，铜钱正面 +3 金！",
        visual = {
            { kind = "card", rank = "J", suit = "S", label = "J·进卡池" },
            { kind = "die", val = 2, label = "2点=召2个" },
            { kind = "coin", coinType = "copper", label = "铜钱+3金" },
        },
        hand = {
            { kind = "card", rank = "J", suit = "S" },
            { kind = "die", type = "normal" },
            { kind = "coin", type = "copper" },
        },
        rigDice = { [2] = 2 },
        coinHeads = { [3] = true },
    },
    [2] = {
        mode = "explain",
        target = "battle",
        bubblePos = "bottom_of_battle",
        title = "点数即召唤数 · 币定花样",
        text = "每把固定从骰子池抽 1 颗骰子投出，掷出 2 点就抽 2 次召唤 2 名红锋罗兰；【铜钱正面】再 +3 金币！",
        nextText = "懂了，看高星合成 →",
    },
    [3] = {
        mode = "wait_throw",
        target = "tray_and_throw",
        bubblePos = "top_of_tray",
        title = "教学 2/4 · 灌铅骰必出 4~6 点",
        text = "再点【抓一把】！灌铅骰稳定掷出 4 点，一次召唤 4 名红锋罗兰；同星 3 个将自动合成 2★！",
        visual = {
            { kind = "card", rank = "J", suit = "H", label = "两张J" },
            { kind = "die", val = 4, label = "灌铅4~6点" },
        },
        hand = {
            { kind = "card", rank = "J", suit = "H" },
            { kind = "card", rank = "J", suit = "D" },
            { kind = "die", type = "lead" },
        },
        rigDice = { [3] = 4 },
        coinHeads = {},
    },
    [4] = {
        mode = "explain",
        target = "battle",
        bubblePos = "bottom_of_battle",
        title = "4 抽爆场！三合一升星",
        text = "掷出 4 点召出 4 名红锋罗兰，凑满 3 个 1★ 自动合成超强 2★ 剑卫！",
        nextText = "继续，试特种骰+硬币 →",
    },
    [5] = {
        mode = "wait_throw",
        target = "tray_and_throw",
        bubblePos = "top_of_tray",
        title = "教学 3/4 · 5点骰 + 幸运币",
        text = "最后一把！投出 5 点召唤，再叠上【幸运币】正面额外 +2 抽，一共召唤 7 名群法女巫！",
        visual = {
            { kind = "die", val = 5, label = "5点=5抽" },
            { kind = "coin", coinType = "lucky", label = "幸运币+2抽" },
        },
        hand = {
            { kind = "card", rank = "Q", suit = "C" },
            { kind = "die", type = "normal" },
            { kind = "coin", type = "lucky" },
        },
        rigDice = { [2] = 5 },
        coinHeads = { [3] = true },
    },
    [6] = {
        mode = "wait_battle",
        target = "throw_btn",
        bubblePos = "top_of_tray",
        title = "教学 4/4 · 星纱薇拉集结，点此开战！",
        text = "5 点骰 + 幸运币 +2 抽 = 共 7 名星纱薇拉并合成 2★！点击高亮的【开战】！",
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
