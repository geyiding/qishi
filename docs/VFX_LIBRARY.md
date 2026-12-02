# 骰子骑士 · 通用特效素材库（VFX Library）

> 本文档由 `scratch/gen_vfx_lua.py` 自动生成，与 `scripts/data/VfxCatalog.lua` 同源。

## 使用方式

1. **新角色一行接入**：在 `Config.UNITS` 新兵种里写 `fxPreset = "fire_mage"`，即可自动获得对应弹道、命中特效、技能特效与音效。
2. **任意位置播放特效**：`battle:Vfx("ice_nova", x, y, { scale = 1.2, rot = 0, silent = false })`（自动播放配套音效）。
3. **飞行道具**：`battle:FireProjectile(kind, src, target, dmg, { sprite = "fireball", hitFx = "fire_explosion", hitScale = 0.7 })`。
4. **状态特效**：敌人身上 `slowT / burnT / poisonT > 0` 时自动循环播放 `slow_frost / burn_dot / poison_dot`。

资源路径：序列帧 `assets/image/vfx/fx_<id>.png`（768×512，3×2 共 6 帧）；飞行道具 `assets/image/vfx/proj_<id>.png`（192×96，朝右）；音效 `assets/audio/sfx/vfx_<sfx>.mp3`。

## 普通攻击

| ID | 名称 | 帧率 | 默认尺寸 | 音效 | 循环 |
|---|---|---|---|---|---|
| `slash_steel` | 钢刃斩 | 18 | 70 | `vfx_slash_light` | 否 |
| `slash_heavy` | 狂暴重劈 | 16 | 96 | `vfx_slash_heavy` | 否 |
| `slash_cross` | 十字双斩 | 18 | 76 | `vfx_slash_light` | 否 |
| `stab_shadow` | 暗影刺击 | 20 | 66 | `vfx_stab` | 否 |
| `claw_beast` | 兽爪撕裂 | 18 | 70 | `vfx_claw` | 否 |
| `smash_ground` | 重锤震地 | 15 | 100 | `vfx_smash` | 否 |
| `shield_bash` | 圣盾猛击 | 16 | 80 | `vfx_shield_bash` | 否 |
| `spear_thrust` | 疾枪突刺 | 20 | 76 | `vfx_spear` | 否 |
| `punch_impact` | 崩拳冲击 | 18 | 70 | `vfx_punch` | 否 |
| `arrow_hit` | 箭矢命中 | 20 | 56 | `vfx_arrow_hit` | 否 |
| `arcane_hit` | 奥术爆裂 | 18 | 76 | `vfx_magic_hit` | 否 |
| `holy_hit` | 圣光闪击 | 18 | 66 | `vfx_holy_hit` | 否 |
| `dark_hit` | 幽冥蚀击 | 16 | 70 | `vfx_dark_hit` | 否 |
| `music_hit` | 音律冲击 | 16 | 66 | `vfx_music_hit` | 否 |
| `gun_hit` | 火药爆击 | 20 | 62 | `vfx_gun_hit` | 否 |
| `nature_hit` | 藤叶缠击 | 16 | 70 | `vfx_nature_hit` | 否 |

## 元素/攻击技能

| ID | 名称 | 帧率 | 默认尺寸 | 音效 | 循环 |
|---|---|---|---|---|---|
| `fire_explosion` | 烈焰爆炸 | 15 | 130 | `vfx_fire_explosion` | 否 |
| `fire_pillar` | 炎柱喷发 | 15 | 120 | `vfx_fire_whoosh` | 否 |
| `meteor_impact` | 陨星坠落 | 14 | 150 | `vfx_meteor` | 否 |
| `ice_nova` | 冰霜新星 | 16 | 130 | `vfx_ice_shatter` | 否 |
| `ice_spikes` | 寒冰尖刺 | 16 | 110 | `vfx_ice_crack` | 否 |
| `frozen_block` | 极寒冰封 | 12 | 80 | `vfx_ice_crack` | 否 |
| `lightning_strike` | 天雷轰顶 | 20 | 130 | `vfx_lightning` | 否 |
| `electric_burst` | 雷光电球 | 18 | 100 | `vfx_electric_zap` | 否 |
| `thunder_ring` | 雷霆震环 | 18 | 130 | `vfx_electric_zap` | 否 |
| `tornado` | 狂风龙卷 | 14 | 120 | `vfx_tornado` | 否 |
| `wind_blades` | 风刃回旋 | 18 | 100 | `vfx_wind_whoosh` | 否 |
| `poison_cloud` | 剧毒瘴云 | 12 | 120 | `vfx_poison` | 否 |
| `acid_splash` | 腐蚀酸液 | 16 | 90 | `vfx_acid` | 否 |
| `earth_spikes` | 裂地岩刺 | 15 | 120 | `vfx_earth` | 否 |
| `water_wave` | 怒涛冲击 | 15 | 130 | `vfx_water` | 否 |
| `shadow_vortex` | 暗影漩涡 | 14 | 120 | `vfx_void` | 否 |
| `void_blackhole` | 虚空黑洞 | 12 | 130 | `vfx_void` | 否 |
| `holy_pillar` | 神圣光柱 | 15 | 120 | `vfx_holy_choir` | 否 |
| `holy_judgement` | 审判圣剑 | 15 | 130 | `vfx_holy_choir` | 否 |
| `blood_burst` | 血魔汲取 | 16 | 90 | `vfx_blood` | 否 |
| `rune_circle` | 奥术法阵 | 14 | 120 | `vfx_magic_cast` | 否 |
| `energy_beam` | 能量光束 | 20 | 110 | `vfx_laser` | 否 |
| `crit_burst` | 暴击星爆 | 20 | 90 | `vfx_crit` | 否 |
| `shockwave_ring` | 冲击波环 | 18 | 130 | `vfx_smash` | 否 |

## 治疗/增益/召唤

| ID | 名称 | 帧率 | 默认尺寸 | 音效 | 循环 |
|---|---|---|---|---|---|
| `heal_burst` | 治愈之光 | 14 | 90 | `vfx_heal` | 否 |
| `heal_circle` | 生命法阵 | 12 | 120 | `vfx_heal` | 否 |
| `shield_bubble` | 护盾结界 | 14 | 100 | `vfx_shield_up` | 否 |
| `buff_attack` | 攻击强化 | 14 | 90 | `vfx_buff_up` | 否 |
| `buff_speed` | 疾速加持 | 16 | 90 | `vfx_buff_up` | 否 |
| `buff_defense` | 铁壁守护 | 14 | 90 | `vfx_shield_up` | 否 |
| `revive_phoenix` | 凤凰涅槃 | 14 | 130 | `vfx_revive` | 否 |
| `summon_portal` | 召唤魔阵 | 14 | 110 | `vfx_summon_fx` | 否 |
| `level_up` | 升星荣光 | 14 | 120 | `vfx_level_up` | 否 |
| `teleport_flash` | 瞬影闪现 | 20 | 90 | `vfx_teleport` | 否 |
| `summon_card` | 卡牌召唤 | 16 | 120 | `vfx_spawn` | 否 |

## 状态/减益

| ID | 名称 | 帧率 | 默认尺寸 | 音效 | 循环 |
|---|---|---|---|---|---|
| `stun_stars` | 眩晕星环 | 12 | 56 | `vfx_stun` | 是 |
| `curse_mark` | 厄运诅咒 | 12 | 70 | `vfx_curse_fx` | 否 |
| `burn_dot` | 灼烧 | 14 | 56 | `vfx_burn` | 是 |
| `poison_dot` | 中毒 | 12 | 56 | `vfx_poison` | 是 |
| `slow_frost` | 冰缓 | 12 | 60 | `vfx_ice_crack` | 是 |
| `armor_break` | 破甲 | 16 | 70 | `vfx_armor_break` | 否 |

## 通用反馈

| ID | 名称 | 帧率 | 默认尺寸 | 音效 | 循环 |
|---|---|---|---|---|---|
| `gold_burst` | 金币迸溅 | 16 | 80 | `vfx_gold_fx` | 否 |
| `death_puff` | 魂散烟尘 | 16 | 80 | `vfx_death_puff` | 否 |
| `spawn_smoke` | 登场烟尘 | 18 | 90 | `vfx_spawn` | 否 |
| `boss_aura` | 魔王威压 | 12 | 150 | `vfx_boss_roar` | 否 |

## 飞行道具

| ID | 名称 |
|---|---|
| `arrow` | 木羽箭 |
| `arrow_fire` | 火焰箭 |
| `ice_shard` | 冰锥 |
| `arcane_orb` | 奥术法球 |
| `fireball` | 火球 |
| `dark_bolt` | 暗影箭 |
| `holy_orb` | 圣光弹 |
| `music_note` | 音符弹 |
| `cannonball` | 炮弹 |
| `lightning_orb` | 雷电球 |
| `poison_glob` | 毒液弹 |
| `wind_blade` | 风刃 |
| `dagger` | 飞刀 |
| `spear` | 投枪 |
| `shuriken` | 手里剑 |
| `rock` | 巨石 |
| `water_orb` | 水弹 |
| `leaf_dart` | 飞叶 |

## 职业特效预设（fxPreset）

| 预设 | 适用职业 | 配置 |
|---|---|---|
| `warrior` | 剑士/战士 | hit=`slash_steel`，hit3=`slash_heavy`，skill=`slash_cross` |
| `berserker` | 狂战士 | hit=`slash_heavy`，hit3=`slash_heavy`，skill=`shockwave_ring` |
| `duelist` | 双刀客 | hit=`slash_cross`，hit3=`slash_cross`，skill=`wind_blades` |
| `paladin` | 圣骑士/坦克 | hit=`shield_bash`，hit3=`shield_bash`，skill=`smash_ground`，cast=`buff_defense` |
| `guardian` | 重锤守卫 | hit=`smash_ground`，hit3=`smash_ground`，skill=`shockwave_ring`，cast=`buff_defense` |
| `assassin` | 刺客 | hit=`stab_shadow`，hit3=`stab_shadow`，skill=`crit_burst`，cast=`teleport_flash` |
| `beast` | 野兽/狼人 | hit=`claw_beast`，hit3=`claw_beast`，skill=`blood_burst` |
| `lancer` | 枪兵 | hit=`spear_thrust`，hit3=`spear_thrust`，skill=`wind_blades` |
| `monk` | 武僧/拳师 | hit=`punch_impact`，hit3=`punch_impact`，skill=`shockwave_ring`，cast=`buff_attack` |
| `archer` | 弓手 | proj=`arrow`，hit=`arrow_hit`，shoot=`bow_shot`，skill=`wind_blades` |
| `fire_archer` | 火焰弓手 | proj=`arrow_fire`，hit=`fire_explosion`，hitScale=`0.5`，shoot=`bow_shot`，skill=`fire_pillar` |
| `arcane_mage` | 奥术法师 | proj=`arcane_orb`，hit=`arcane_hit`，shoot=`magic_cast`，skill=`rune_circle`，cast=`rune_circle` |
| `fire_mage` | 火焰法师 | proj=`fireball`，hit=`fire_explosion`，hitScale=`0.7`，shoot=`fire_whoosh`，skill=`meteor_impact`，cast=`rune_circle` |
| `frost_mage` | 冰霜法师 | proj=`ice_shard`，hit=`ice_nova`，hitScale=`0.6`，shoot=`ice_crack`，skill=`ice_spikes`，status=`slow_frost` |
| `storm_mage` | 雷电法师 | proj=`lightning_orb`，hit=`electric_burst`，hitScale=`0.7`，shoot=`electric_zap`，skill=`lightning_strike` |
| `necromancer` | 死灵/术士 | proj=`dark_bolt`，hit=`dark_hit`，shoot=`dark_hit`，skill=`summon_portal`，cast=`shadow_vortex` |
| `void_caller` | 虚空法师 | proj=`dark_bolt`，hit=`shadow_vortex`，hitScale=`0.6`，skill=`void_blackhole` |
| `priest` | 牧师/治疗 | proj=`holy_orb`，hit=`holy_hit`，skill=`heal_burst`，cast=`heal_circle`，shield=`shield_bubble` |
| `templar` | 审判者 | proj=`holy_orb`，hit=`holy_hit`，skill=`holy_judgement`，cast=`holy_pillar` |
| `bard` | 吟游诗人 | proj=`music_note`，hit=`music_hit`，skill=`buff_attack`，cast=`buff_speed` |
| `cannoneer` | 炮手 | proj=`cannonball`，hit=`fire_explosion`，hitScale=`0.75`，shoot=`gun_hit`，skill=`meteor_impact` |
| `gunner` | 火枪手 | proj=`cannonball`，projScale=`0.55`，hit=`gun_hit`，shoot=`gun_hit`，skill=`crit_burst` |
| `druid` | 德鲁伊 | proj=`leaf_dart`，hit=`nature_hit`，skill=`heal_circle`，cast=`nature_hit` |
| `plaguebearer` | 毒师 | proj=`poison_glob`，hit=`acid_splash`，skill=`poison_cloud`，status=`poison_dot` |
| `windwalker` | 风行者 | proj=`wind_blade`，hit=`wind_blades`，hitScale=`0.6`，shoot=`wind_whoosh`，skill=`tornado` |
| `ninja` | 忍者 | proj=`shuriken`，hit=`stab_shadow`，shoot=`wind_whoosh`，skill=`teleport_flash` |
| `knife_thrower` | 飞刀手 | proj=`dagger`，hit=`stab_shadow`，shoot=`stab`，skill=`crit_burst` |
| `javelineer` | 投枪手 | proj=`spear`，hit=`spear_thrust`，shoot=`spear`，skill=`earth_spikes` |
| `geomancer` | 大地术士 | proj=`rock`，hit=`earth_spikes`，hitScale=`0.6`，shoot=`earth`，skill=`smash_ground` |
| `tidecaller` | 潮汐祭司 | proj=`water_orb`，hit=`water_wave`，hitScale=`0.55`，shoot=`water`，skill=`water_wave` |
| `phoenix` | 凤凰/复活 | proj=`fireball`，hit=`fire_explosion`，hitScale=`0.6`，skill=`revive_phoenix` |
| `laser_mech` | 能量机兵 | proj=`arcane_orb`，hit=`energy_beam`，hitScale=`0.6`，shoot=`laser`，skill=`energy_beam` |

## 音效清单

| Key | 描述 | 时长 |
|---|---|---|
| `vfx_slash_light` | 清脆利落的钢剑挥砍破风声，带金属嗡鸣，手游打击感，短促 | 0.6s |
| `vfx_slash_heavy` | 沉重巨剑横劈的呼啸破风与猛烈斩击爆裂声，厚重有力，手游打击感 | 0.9s |
| `vfx_stab` | 匕首快速突刺的锐利嗖声与刺入闷响，暗影刺客，短促 | 0.5s |
| `vfx_claw` | 野兽利爪撕裂的刷刷三连抓挠声带低吼，短促 | 0.6s |
| `vfx_smash` | 重锤砸地的低沉轰隆震地声伴随碎石飞溅，冲击波，有力 | 1.0s |
| `vfx_shield_bash` | 金属盾牌猛击的铿锵撞击声带神圣光效余韵 | 0.7s |
| `vfx_spear` | 长枪突刺的尖锐破空声与命中闷响，短促 | 0.6s |
| `vfx_punch` | 拳头重击的嘭声爆裂打击感，格斗游戏风，短促 | 0.5s |
| `vfx_bow_shot` | 弓弦松开的嘣声与箭矢嗖地飞出的破空声 | 0.5s |
| `vfx_arrow_hit` | 箭矢命中的笃声带清脆碎响，短促 | 0.4s |
| `vfx_magic_cast` | 奥术法阵展开的魔法吟唱嗡鸣与闪亮上扬音效，奇幻手游 | 1.0s |
| `vfx_magic_hit` | 魔法法球爆裂的闪亮能量炸开声，带水晶般碎响 | 0.7s |
| `vfx_holy_hit` | 圣光闪击的清亮钟声与闪烁光效音 | 0.7s |
| `vfx_dark_hit` | 暗影魔法命中的低沉诡异嘶吼与幽灵哀鸣 | 0.8s |
| `vfx_music_hit` | 轻快的竖琴与铃音拨弦音符爆开声，悦耳奇幻 | 0.7s |
| `vfx_gun_hit` | 火药枪的砰声与子弹命中金属的叮当声 | 0.5s |
| `vfx_nature_hit` | 藤蔓抽打与树叶沙沙飞舞的自然魔法声 | 0.7s |
| `vfx_fire_explosion` | 火球爆炸的猛烈轰鸣与火焰呼啸，低频冲击，手游爽快 | 1.2s |
| `vfx_fire_whoosh` | 火焰柱喷发的呼呼烈焰声 | 1.0s |
| `vfx_meteor` | 陨石坠落的呼啸下坠声后接巨大爆炸轰鸣与碎石落地 | 1.6s |
| `vfx_ice_shatter` | 冰霜新星爆发的寒气呼啸与冰晶碎裂叮当声 | 1.0s |
| `vfx_ice_crack` | 冰块凝结与咔嚓碎裂的清脆冰裂声 | 0.8s |
| `vfx_lightning` | 天雷劈落的炸裂雷鸣与电流噼啪声，震撼 | 1.2s |
| `vfx_electric_zap` | 电球放电的滋滋电流声与噼啪电弧 | 0.8s |
| `vfx_wind_whoosh` | 风刃回旋的锐利呼呼破风声 | 0.7s |
| `vfx_tornado` | 龙卷风旋转呼啸的狂风声 | 1.5s |
| `vfx_poison` | 毒雾弥漫的咕嘟冒泡与嘶嘶毒气声 | 1.0s |
| `vfx_acid` | 酸液飞溅腐蚀的嗤嗤滋滋声 | 0.7s |
| `vfx_earth` | 岩刺破土而出的轰隆碎石崩裂声 | 1.0s |
| `vfx_water` | 巨浪拍击的哗啦水花冲击声 | 1.2s |
| `vfx_void` | 虚空黑洞吸扯的低沉嗡鸣与反向吸入音效，诡秘 | 1.4s |
| `vfx_holy_choir` | 神圣光柱降临的天使合唱和声与明亮钟鸣 | 1.4s |
| `vfx_blood` | 血魔汲取的黏稠吸扯声与心跳低鸣 | 0.8s |
| `vfx_laser` | 能量光束发射的高频嗡鸣激光声 | 0.9s |
| `vfx_crit` | 暴击的强力爆裂打击声带闪亮叮音，非常爽快 | 0.6s |
| `vfx_heal` | 治疗魔法的柔和上扬闪烁铃音与竖琴滑音 | 1.0s |
| `vfx_shield_up` | 护盾展开的能量嗡鸣与水晶闪光声 | 0.9s |
| `vfx_buff_up` | 增益强化的上扬能量充能音效，振奋 | 0.9s |
| `vfx_revive` | 凤凰复活的火焰振翅声与神圣上扬和弦 | 1.6s |
| `vfx_summon_fx` | 召唤法阵开启的神秘低鸣与烟雾涌出声 | 1.2s |
| `vfx_level_up` | 升星成功的华丽上扬号角与闪亮星星叮咚声，奖励感强 | 1.4s |
| `vfx_teleport` | 瞬移闪现的嗖一声与空间扭曲闪光音 | 0.6s |
| `vfx_stun` | 眩晕的卡通咚声与星星旋转叮叮声 | 0.8s |
| `vfx_curse_fx` | 诅咒降临的阴森低语与邪恶回响 | 1.0s |
| `vfx_burn` | 持续燃烧的噼啪火焰小声 | 0.8s |
| `vfx_armor_break` | 盔甲碎裂的金属崩碎声 | 0.7s |
| `vfx_gold_fx` | 一把金币叮叮当当洒落的清脆声 | 0.8s |
| `vfx_death_puff` | 敌人消散的噗一声轻烟与幽魂飘散音 | 0.7s |
| `vfx_spawn` | 单位登场的噗地魔法烟雾声带闪亮音 | 0.6s |
| `vfx_boss_roar` | 魔王愤怒咆哮的低沉怒吼与暗黑能量涌动 | 1.6s |
