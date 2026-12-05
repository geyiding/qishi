---@diagnostic disable: undefined-global
-- scripts/game/Assets.lua
-- 统一资产注册表（AssetFallback）：存在外部 PNG 贴图即渲染贴图，缺失时自动回退至程序化 NanoVG 绘制。
-- 路径相对于 assets/ 资源根（如 "image/table/die_1.png"）。

local Assets = {}

Assets.PATHS = {
    -- 骰面
    die_1   = "image/table/die_1.png",
    die_2   = "image/table/die_2.png",
    die_3   = "image/table/die_3.png",
    die_4   = "image/table/die_4.png",
    die_5   = "image/table/die_5.png",
    die_6   = "image/table/die_6.png",
    die_doom = "image/table/die_doom.png",
    -- 牌面与牌背
    card_J     = "image/table/card_J.png",
    card_Q     = "image/table/card_Q.png",
    card_K     = "image/table/card_K.png",
    card_A     = "image/table/card_A.png",
    card_W     = "image/table/card_joker.png",
    card_X     = "image/table/card_skull.png",
    card_back  = "image/table/card_back.png",
    -- 花色
    suit_S = "image/table/suit_S.png",
    suit_H = "image/table/suit_H.png",
    suit_C = "image/table/suit_C.png",
    suit_D = "image/table/suit_D.png",
    -- 硬币正反面
    coin_copper_h  = "image/table/coin_copper_h.png",
    coin_copper_t  = "image/table/coin_copper_t.png",
    coin_lucky_h   = "image/table/coin_lucky_h.png",
    coin_lucky_t   = "image/table/coin_lucky_t.png",
    coin_gambler_h = "image/table/coin_gambler_h.png",
    coin_gambler_t = "image/table/coin_gambler_t.png",
    coin_copy_h    = "image/table/coin_copy_h.png",
    coin_copy_t    = "image/table/coin_copy_t.png",
    coin_eagle_h   = "image/table/coin_eagle_h.png",
    coin_eagle_t   = "image/table/coin_eagle_t.png",
    coin_berserk_h = "image/table/coin_berserk_h.png",
    coin_berserk_t = "image/table/coin_berserk_t.png",
    coin_holy_h    = "image/table/coin_holy_h.png",
    coin_holy_t    = "image/table/coin_holy_t.png",
    coin_thunder_h = "image/table/coin_thunder_h.png",
    coin_thunder_t = "image/table/coin_thunder_t.png",
    coin_crown_h   = "image/table/coin_crown_h.png",
    coin_crown_t   = "image/table/coin_crown_t.png",
    -- 棋子
    unit_sword         = "image/unit/unit_sword.png",
    unit_shield        = "image/unit/unit_shield.png",
    unit_mage          = "image/unit/unit_mage.png",
    unit_bow           = "image/unit/unit_bow.png",
    unit_necro         = "image/unit/unit_necro.png",
    unit_priest        = "image/unit/unit_priest.png",
    unit_bard          = "image/unit/unit_bard.png",
    unit_assassin      = "image/unit/unit_assassin.png",
    unit_cannon        = "image/unit/unit_cannon.png",
    unit_minion        = "image/unit/unit_minion.png",
    unit_sword_awaken  = "image/unit/unit_sword_awaken.png",
    unit_shield_awaken = "image/unit/unit_shield_awaken.png",
    unit_mage_awaken   = "image/unit/unit_mage_awaken.png",
    unit_bow_awaken    = "image/unit/unit_bow_awaken.png",
    unit_necro_awaken    = "image/unit/unit_necro_awaken.png",
    unit_cannon_awaken   = "image/unit/unit_cannon_awaken.png",
    unit_assassin_awaken = "image/unit/unit_assassin_awaken.png",
    unit_priest_awaken   = "image/unit/unit_priest_awaken.png",
    unit_bard_awaken     = "image/unit/unit_bard_awaken.png",
    unit_plague          = "image/unit/unit_plague.png",
    unit_plague_awaken   = "image/unit/unit_plague_awaken.png",
    unit_smith           = "image/unit/unit_smith.png",
    unit_smith_awaken    = "image/unit/unit_smith_awaken.png",
    unit_oracle          = "image/unit/unit_oracle.png",
    unit_oracle_awaken   = "image/unit/unit_oracle_awaken.png",
    unit_lich            = "image/unit/unit_lich.png",
    unit_lich_awaken     = "image/unit/unit_lich_awaken.png",
    unit_myth_paladin     = "image/unit/unit_myth_paladin.png",
    unit_myth_frostbow    = "image/unit/unit_myth_frostbow.png",
    unit_myth_shadowblade = "image/unit/unit_myth_shadowblade.png",
    unit_myth_hellforge   = "image/unit/unit_myth_hellforge.png",
    unit_divine          = "image/unit/unit_divine.png",
    -- 敌人
    enemy_slime    = "image/enemy/enemy_slime.png",
    enemy_skeleton = "image/enemy/enemy_skeleton.png",
    enemy_bat      = "image/enemy/enemy_bat.png",
    enemy_imp      = "image/enemy/enemy_imp.png",
    enemy_swarm    = "image/enemy/enemy_swarm.png",
    enemy_armored  = "image/enemy/enemy_armored.png",
    enemy_drake    = "image/enemy/enemy_drake.png",
    enemy_burrower = "image/enemy/enemy_burrower.png",
    enemy_boss     = "image/enemy/enemy_boss.png",
    -- 地形与机关牌
    field_frost  = "image/battle/field_frost.png",
    field_forge  = "image/battle/field_forge.png",
    field_spike  = "image/battle/field_spike.png",
    field_tower  = "image/battle/field_tower.png",
    field_venom  = "image/battle/field_venom.png",
    field_aegis  = "image/battle/field_aegis.png",
    field_perch  = "image/battle/field_perch.png",
    field_storm  = "image/battle/field_storm.png",
    field_blood  = "image/battle/field_blood.png",
    field_crypt  = "image/battle/field_crypt.png",
    -- 装备与惊喜盲盒
    equip_blood_blade     = "image/equip/equip_blood_blade.png",
    equip_swift_feather   = "image/equip/equip_swift_feather.png",
    equip_titan_armor     = "image/equip/equip_titan_armor.png",
    equip_crit_dagger     = "image/equip/equip_crit_dagger.png",
    equip_arcane_tome     = "image/equip/equip_arcane_tome.png",
    equip_thorns_crown    = "image/equip/equip_thorns_crown.png",
    equip_venom_blade     = "image/equip/equip_venom_blade.png",
    equip_frost_core      = "image/equip/equip_frost_core.png",
    equip_storm_coil      = "image/equip/equip_storm_coil.png",
    relic_crimson_edge    = "image/equip/relic_crimson_edge.png",
    relic_chrono_tome     = "image/equip/relic_chrono_tome.png",
    relic_aegis_crown     = "image/equip/relic_aegis_crown.png",
    relic_titan_cleaver   = "image/equip/relic_titan_cleaver.png",
    relic_gale_fang       = "image/equip/relic_gale_fang.png",
    relic_soul_scepter    = "image/equip/relic_soul_scepter.png",
    relic_plague_furnace  = "image/equip/relic_plague_furnace.png",
    relic_winter_heart    = "image/equip/relic_winter_heart.png",
    relic_thunder_wrath   = "image/equip/relic_thunder_wrath.png",
    mount_warhorse        = "image/equip/mount_warhorse.png",
    mount_bonedragon      = "image/equip/mount_bonedragon.png",
    mount_griffin         = "image/equip/mount_griffin.png",
    mount_goldcat         = "image/equip/mount_goldcat.png",
    mount_tortoise        = "image/equip/mount_tortoise.png",
    mount_frostwolf       = "image/equip/mount_frostwolf.png",
    mount_pegasus         = "image/equip/mount_pegasus.png",
    mount_bloodbear       = "image/equip/mount_bloodbear.png",
    icon_mystery_box      = "image/equip/icon_mystery_box.png",
    icon_mystery_box_open = "image/equip/icon_mystery_box_open.png",
    icon_equip_bag        = "image/equip/icon_equip_bag.png",
    -- 本把结算弹窗（一体祭台与概念图重绘套件）
    rv_altar      = "image/reveal/rv_altar.png",
    rv_cell_frame = "image/reveal/rv_cell_frame.png",
    rv_skip       = "image/reveal/rv_skip.png",
    rv_title      = "image/reveal/rv_title.png",
    rv_parchment  = "image/reveal/rv_parchment.png",
    rv_ribbon     = "image/reveal/rv_ribbon.png",
    rv_slot       = "image/reveal/rv_slot.png",
    rv_tray       = "image/reveal/rv_tray.png",
    rv_cell       = "image/reveal/rv_cell.png",
    rv_banner     = "image/reveal/rv_banner.png",
    rv_badge      = "image/reveal/rv_badge.png",
    -- 通用图标
    icon_flag         = "image/icon/icon_flag.png",
    icon_heart        = "image/icon/icon_heart.png",
    icon_coin         = "image/icon/icon_coin.png",
    icon_clover       = "image/icon/icon_clover.png",
    icon_clover_empty = "image/icon/icon_clover_empty.png",
    icon_crown        = "image/icon/icon_crown.png",
    icon_bolt         = "image/icon/icon_bolt.png",
    icon_close        = "image/icon/icon_close.png",
    icon_star         = "image/icon/icon_star.png",
    icon_bag          = "image/icon/icon_bag.png",
    icon_gear         = "image/icon/icon_gear.png",
    icon_codex        = "image/icon/icon_codex.png",
    icon_auto         = "image/icon/icon_auto.png",
    icon_sound        = "image/icon/icon_sound.png",
    icon_guide_book   = "image/icon/icon_guide_book.png",
    icon_tutorial_clap = "image/icon/icon_tutorial_clap.png",
    icon_music_note   = "image/icon/icon_music_note.png",
    icon_sfx_horn     = "image/icon/icon_sfx_horn.png",
    icon_haptic_tap   = "image/icon/icon_haptic_tap.png",
    icon_cloud_sync   = "image/icon/icon_cloud_sync.png",
    icon_gift_box     = "image/icon/icon_gift_box.png",
    icon_notice_scroll = "image/icon/icon_notice_scroll.png",
    icon_home_house   = "image/icon/icon_home_house.png",
    icon_title_swords = "image/icon/icon_title_swords.png",
    icon_title_cards  = "image/icon/icon_title_cards.png",
    -- 场景与 UI 皮肤
    battlefield_bg  = "image/battle/battlefield_bg.png",
    card_frame_ally  = "image/battle/card_frame_ally.png",     -- 战场卡牌封面（中间透明镂空，形象画在镂空里）
    card_frame_enemy = "image/battle/card_frame_enemy.png",
    table_bg        = "image/table/table_bg.png",
    title_bg        = "image/ui/title_bg.png",
    title_logo      = "image/ui/title_logo.png",
    ui_panel_parchment        = "image/ui/ui_panel_parchment.png",
    ui_panel_parchment_body   = "image/ui/ui_panel_parchment_body.png",
    ui_panel_parchment_header = "image/ui/ui_panel_parchment_header.png",
    ui_btn_primary            = "image/ui/ui_btn_primary.png",
    ui_btn_secondary = "image/ui/ui_btn_secondary.png",
    ui_btn_green    = "image/ui/ui_btn_green.png",
    ui_btn_danger   = "image/ui/ui_btn_danger.png",
    ui_btn_hero_cta = "image/ui/ui_btn_hero_cta.png",
    ui_hud_bar      = "image/ui/ui_hud_bar.png",
    ui_parch_row    = "image/ui/ui_parch_row.png",
    ui_toggle_on    = "image/ui/ui_toggle_on.png",
    ui_toggle_off   = "image/ui/ui_toggle_off.png",
    ui_round_btn    = "image/ui/ui_round_btn.png",
    ui_panel        = "image/ui/ui_panel.png",
    ui_cell         = "image/ui/ui_cell.png",
    ui_cell_selected = "image/ui/ui_cell_selected.png",
    ui_ribbon       = "image/ui/ui_ribbon.png",
    ui_pill         = "image/ui/ui_pill.png",
    ui_shrine       = "image/ui/ui_shrine.png",
}

local imgCache = {}
local sizeCache = {}
local existsCache = {}

function Assets.Path(key)
    return Assets.PATHS[key]
end

function Assets.Has(key)
    local path = Assets.PATHS[key]
    if not path then return false end
    if imgCache[path] and imgCache[path] > 0 then return true end
    if existsCache[path] ~= nil then return existsCache[path] end
    local ok = false
    if cache and cache.Exists and cache:Exists(path) then
        ok = true
    elseif fileSystem and fileSystem.FileExists and (fileSystem:FileExists("assets/" .. path) or fileSystem:FileExists(path)) then
        ok = true
    end
    if ok then existsCache[path] = true end
    return ok
end

function Assets.Get(nvg, key)
    local path = Assets.PATHS[key]
    if not path or not nvg or type(nvgCreateImage) ~= "function" then return 0 end
    local id = imgCache[path]
    if id and id > 0 then return id end
    local handle = nvgCreateImage(nvg, path, 0)
    if handle and handle > 0 then
        imgCache[path] = handle
        existsCache[path] = true
        if type(nvgImageSize) == "function" then
            local w, h = nvgImageSize(nvg, handle)
            if w and w > 4 and h and h > 4 then
                sizeCache[path] = { w, h }
            end
        end
        return handle
    end
    return 0
end

function Assets.GetSize(nvg, key)
    local path = Assets.PATHS[key]
    if not path then return 0, 0 end
    local id = Assets.Get(nvg, key)
    if id <= 0 then return 0, 0 end
    -- 实时查询 NanoVG 纹理真实宽高（适配 TapTap Maker DWP 异步流式加载热替换占位图后的尺寸变化）
    if nvg and type(nvgImageSize) == "function" then
        local w, h = nvgImageSize(nvg, id)
        if w and w > 4 and h and h > 4 then
            local sz = sizeCache[path]
            if sz then
                sz[1], sz[2] = w, h
            else
                sizeCache[path] = { w, h }
            end
            return w, h
        elseif w and w > 0 and h and h > 0 then
            -- DWP 占位图（如 1x1 / 2x2 / 4x4）尚未加载完：不污染 sizeCache，等待真实图到位
            return 0, 0
        end
    end
    local sz = sizeCache[path]
    if sz then return sz[1], sz[2] end
    return 0, 0
end

function Assets.Draw(nvg, key, x, y, w, h, alpha, radius)
    local id = Assets.Get(nvg, key)
    if id <= 0 or type(nvgImagePattern) ~= "function" then return false end
    local paint = nvgImagePattern(nvg, x, y, w, h, 0, id, alpha or 1)
    nvgBeginPath(nvg)
    if radius and radius > 0 then
        nvgRoundedRect(nvg, x, y, w, h, radius)
    else
        nvgRect(nvg, x, y, w, h)
    end
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
    return true
end

function Assets.DrawCover(nvg, key, x, y, w, h, alpha)
    local id = Assets.Get(nvg, key)
    if id <= 0 or type(nvgImagePattern) ~= "function" then return false end
    local iw, ih = Assets.GetSize(nvg, key)
    local dx, dy, dw, dh = x, y, w, h
    if iw > 0 and ih > 0 and w > 0 and h > 0 then
        local ir, br = iw / ih, w / h
        if ir > br then
            dh = h
            dw = h * ir
            dx = x - (dw - w) / 2
        else
            dw = w
            dh = w / ir
            dy = y - (dh - h) / 2
        end
    end
    local paint = nvgImagePattern(nvg, dx, dy, dw, dh, 0, id, alpha or 1)
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
    return true
end

function Assets.DrawContain(nvg, key, x, y, w, h, alpha, radius)
    local id = Assets.Get(nvg, key)
    if id <= 0 or type(nvgImagePattern) ~= "function" then return false end
    local iw, ih = Assets.GetSize(nvg, key)
    local dx, dy, dw, dh = x, y, w, h
    if iw > 0 and ih > 0 and w > 0 and h > 0 then
        local ir, br = iw / ih, w / h
        if ir > br then
            dw = w
            dh = w / ir
            dy = y + (h - dh) / 2
        else
            dh = h
            dw = h * ir
            dx = x + (w - dw) / 2
        end
    end
    local paint = nvgImagePattern(nvg, dx, dy, dw, dh, 0, id, alpha or 1)
    nvgBeginPath(nvg)
    if radius and radius > 0 then
        nvgRoundedRect(nvg, dx, dy, dw, dh, radius)
    else
        nvgRect(nvg, dx, dy, dw, dh)
    end
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
    return true
end

local function drawSlice(nvg, id, iw, ih, dx, dy, dw, dh, sx, sy, sw, sh, alpha)
    if dw <= 0 or dh <= 0 or sw <= 0 or sh <= 0 then return end
    local scaleX = dw / sw
    local scaleY = dh / sh
    local ox = dx - sx * scaleX
    local oy = dy - sy * scaleY
    local paint = nvgImagePattern(nvg, ox, oy, iw * scaleX, ih * scaleY, 0, id, alpha or 1)
    nvgBeginPath(nvg)
    nvgRect(nvg, dx, dy, dw, dh)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
end

function Assets.DrawNineSlice(nvg, key, x, y, w, h, slice, dstSlice, alpha)
    local id = Assets.Get(nvg, key)
    if id <= 0 or type(nvgImagePattern) ~= "function" then return false end
    local iw, ih = Assets.GetSize(nvg, key)
    if iw <= 0 or ih <= 0 then
        return Assets.Draw(nvg, key, x, y, w, h, alpha)
    end
    local st, sr, sb, sl = slice[1], slice[2], slice[3], slice[4]
    local dt = dstSlice and dstSlice[1] or st
    local dr = dstSlice and dstSlice[2] or sr
    local db = dstSlice and dstSlice[3] or sb
    local dl = dstSlice and dstSlice[4] or sl
    local cw = w - dl - dr
    local ch = h - dt - db
    local scw = iw - sl - sr
    local sch = ih - st - sb
    if cw <= 0 or ch <= 0 or scw <= 0 or sch <= 0 then
        return Assets.Draw(nvg, key, x, y, w, h, alpha)
    end
    drawSlice(nvg, id, iw, ih, x, y, dl, dt, 0, 0, sl, st, alpha)
    drawSlice(nvg, id, iw, ih, x + dl, y, cw, dt, sl, 0, scw, st, alpha)
    drawSlice(nvg, id, iw, ih, x + dl + cw, y, dr, dt, sl + scw, 0, sr, st, alpha)
    drawSlice(nvg, id, iw, ih, x, y + dt, dl, ch, 0, st, sl, sch, alpha)
    drawSlice(nvg, id, iw, ih, x + dl, y + dt, cw, ch, sl, st, scw, sch, alpha)
    drawSlice(nvg, id, iw, ih, x + dl + cw, y + dt, dr, ch, sl + scw, st, sr, sch, alpha)
    drawSlice(nvg, id, iw, ih, x, y + dt + ch, dl, db, 0, st + sch, sl, sb, alpha)
    drawSlice(nvg, id, iw, ih, x + dl, y + dt + ch, cw, db, sl, st + sch, scw, sb, alpha)
    drawSlice(nvg, id, iw, ih, x + dl + cw, y + dt + ch, dr, db, sl + scw, st + sch, sr, sb, alpha)
    return true
end

function Assets.ResetCache()
    imgCache = {}
    sizeCache = {}
    existsCache = {}
end

return Assets
