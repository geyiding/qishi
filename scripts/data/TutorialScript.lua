-- scripts/data/TutorialScript.lua
-- 第一关之前的固定教学关卡脚本与步骤定义：
--   · 3 把完全固定的抛掷配置（精确人头牌、精确骰面点数、精确硬币正反），逐层教学点数、组合与神兵效果
--   · 气泡对话文案 + 可视化小图例 + 高亮交互区域锁定

local TutorialScript = {}

TutorialScript.WAVE_ENEMIES = { "slime", "slime", "slime", "slime" }

TutorialScript.STEPS = {
    [1] = {
        mode = "wait_throw",
        target = "tray_and_throw",
        bubblePos = "top_of_tray",
        title = "教学 1/4 · 牌定兵种，骰定人数",
        text = "点高亮的【牌桌】或【抓一把】抛出第一把！看看「J 牌」「6 点骰」「铜钱」各自带来什么效果。",
        visual = {
            { kind = "card", rank = "J", suit = "S", label = "J·剑卫" },
            { kind = "die", val = 6, label = "6点=2兵" },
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
        title = "牌定谁 · 骰定多 · 币定花样",
        text = "【J 牌】招出前排剑卫；【6 点骰】（每3点出1兵，4~6点=2兵）配对后招出 2 名剑卫；【铜钱正面】额外 +3 金币！",
        nextText = "懂了，看下一种组合 →",
    },
    [3] = {
        mode = "wait_throw",
        target = "tray_and_throw",
        bubblePos = "top_of_tray",
        title = "教学 2/4 · 牌对子升星 & 骰对子翻倍",
        text = "再点【抓一把】！这次同时投出两张【J 牌】和两颗【4 点骰】，看看相同点数会触发什么组合！",
        visual = {
            { kind = "combo", key = "pair_card", label = "牌对子 +1★" },
            { kind = "combo", key = "pair_dice", label = "骰对子 ×1.5" },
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
        title = "双对子爆发！同点即触发组合",
        text = "两张【J】触发「牌·对子」，新兵直接 2★；两颗【4 点】触发「骰·对子」，出兵 ×1.5！同星 3 个棋子还会自动合星！",
        nextText = "继续，试最后一招 →",
    },
    [5] = {
        mode = "wait_throw",
        target = "tray_and_throw",
        bubblePos = "top_of_tray",
        title = "教学 3/4 · 666 天降神兵与幸运币",
        text = "最后一把！点【抓一把】体验三颗【6 点】「666」神兵降临 + 【Q 女巫】+ 【幸运币】！",
        visual = {
            { kind = "combo", key = "six", label = "666 天降3★" },
            { kind = "coin", coinType = "lucky", label = "幸运币 兵+2" },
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
        title = "教学 4/4 · 神兵降临，点此开战！",
        text = "三颗【6 点】召出了 3★ 金翼神射手，【Q 牌】召出后排群法女巫！点击高亮的【开战】迎击敌军！",
    },
    [7] = {
        mode = "battle_watch",
        target = nil,
        bubblePos = "top_hud",
        title = "自动战斗演练中",
        text = "前排抗伤、后排群法与 3★ 神兵会自动击败来袭敌军！等待敌军全灭即可完成教学。",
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
