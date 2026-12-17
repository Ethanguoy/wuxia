# 架构速查（v1.0 开发中，cloud/robustness 分支）

读代码时的备忘，写新内容前先看这里，省得把已有能力重写一遍。
行数与文件会变，以仓库现状为准。内容设计见 `docs/DESIGN.md`。

## 工程

- Godot 4.8，GL Compatibility，视口 640×360（窗口 1280×720，stretch=canvas_items），贴图默认最近邻。
- 场景树：`scenes/<map>.tscn`（根 Node2D + 脚本）→ `Map`(TileMap 场景) / `Effects/PathDots` / `Effects/ClickMarker` /
  `World`(y_sort) / `Overhead` / `HUD`(CanvasLayer，脚本 hud.gd)。
- Autoload：`Game`（scripts/autoload/game.gd）、`Audio`（scripts/autoload/audio.gd）。
- 输入动作：move_left/right/up/down、interact(E/空格)、attack(J)、party(C)、cancel(Esc)。
  HUD 的功能键（B 行囊 / Q 任务 / M 舆图）在 `hud.gd` 里用 physical_keycode 处理。

## Game（全局状态）

- 信号：`quest_changed / coins_changed / party_changed / items_changed / inv_changed / quests_changed`；
  输入锁按令牌（`lock_input/unlock_input/clear_input_locks`，FieldMap 进场清 "scene" 以外的锁）。
- 序章阶段机：`enum Stage {MEET_ELDER, MEET_SMITH, MEET_TRAINER, HIT_DUMMY, DUMMY_DONE, CLEAR_BANDITS, REPORT, DONE}`；
  `Stage.DONE` 之后走数据驱动的任务链（`Quests`）。
- 队伍：`Member` 内部类（id/name/level/xp/max_hp/hp/atk/max_mp/mp/spd/points/`equip{}`），
  `exp_needed() = 35 × 等级^1.8`（按自动通关实测经验收入标定，见"数值"一节）；
  `ROSTER` 六人 hero/yan/shen/tie/mo/ye；`party`（上阵）/ `reserve`（后备）；`MAX_LEVEL=30`、`MAX_PARTY=6`、`MAX_ACTIVE=4`；
  每级 2 点（生命+20 / 武力+3 / 法力+10 / 速度+2）；后备成员同样分经验。
  接口：`all_members/member/has_member/add_member/set_active/move_in_party/max_hp_of/atk_of/def_of/max_mp_of/spd_of/crit_of/
  allocate/unspent_points/skills_of/clamp_vitals`。
- 背包：`inv`（物品 id → 数量）、`gear`（装备实例 `{uid, id, plus, gems}`）；
  `add_item/remove_item/item_count/sell_item/sell_gear/use_item_on`。`add_item` 一定会触发 `quest_event("collect", id)`。
- 装备：`add_gear/gear_by_uid/wearer_of/equip/unequip/enhance/socket_gem/unsocket_gem/merge_gems`。
- 任务：`quest_state/quest_count/quest_available/accept_quest/quest_event(kind,key,n)/turn_in_quest/tracked_quest/
  current_main/quest_objective/quest_text/quest_target()/zone_of_target`。
  `_auto_accept()` 在升级、交任务、进场、读档后调用；`_auto_turn_in()` 自动交付没写复命人的任务。
- 悬赏 / 试炼塔 / 擂台：`bounty_def/bounty_done/claim_bounty`、`tower_encounter/tower_win`（通关打标记 `tower_N`）、
  `arena_encounter/arena_tier_def/arena_win`（打标记 `arena_N`）。
- 地图：`map_unlocked(id)`（village 恒通、wild 看序章、其余看标记 `map_<id>`）、`goto_map(id, spawn)`、`goto_scene(path)`
  （淡入淡出 + 输入锁 + 自动存档）；`in_game` 为真才存档。
- 商店：`shop_goods/shop_title/price_of/buy/is_upgrade/good`（`Items.SHOPS` 的货架；老 `GOODS` 仍给村里铁匠铺用）。
- 战斗结算：`grant_reward(exp, coins, drops)`；每场胜利后回复 `REST_PCT = 25%` 气血。
- 存档：v2（背包、装备、任务、队伍、塔/擂台/悬赏），原子写入 + `.bak`，兼容 v1。
- 其他：`art(id, kind)` → `assets/art/characters/<kind>/<id>.png`（face/portrait/sprite）；调试 `WUXIA_DEBUG=1`。

## 数据表（scripts/data/，全部是 const 字典 + 静态函数，`validate()` 由自检调用）

- `Items`：`RARITY_NAMES/COLORS`、`SLOTS`(weapon/armor/charm)、`STAT_KEYS`、`DEFS`、`SHOPS`(smith/hunter/drug/gear/gem)、
  `ENHANCE_STONE`、`GEM_MERGE`、`SELL_RATE`、`ALIASES`；`has/def/name_of/type_of/rarity_of/glyph_of/sockets_of/sell_price/
  gear_stat/enhance_cost/gem_next/stat_text/instance_stats`。丹药 `use.kind`：heal/mp/revive/status/cleanse。
- `Skills`：`STATUS/STATUS_HELP/BOSS_RESIST/DEFS/LEARN`；`learned(member_id, level)/next_learn/sanitize(skill)`。
- `Quests`：`DEFS`（主线 m101–m508、支线 s001–s010）、`MAIN_ORDER`、`BOUNTIES`、`TOWER`(15 层)、`ARENA`(3 档)；`def/npc_name`。
  任务字段：type(talk/kill/collect/reach/flag/level)、target、count、giver、turn_in、requires、min_level、auto、rewards
  （coins/exp/items/gear/join/unlock/flags）。
- `Maps`：`ZONES`（village/wild/town/fort/swamp/snow/mech）、`ORDER`；`def/has/scene_of/title_of/size_of/solid_chars/id_of_scene`。
- `Bestiary`：`SPECIES`（30+ 物种）、`WILD_KINDS`（据点：species/pack(swarm|leader|solo|fixed)/aggro/roam/respawn/speed/chase/bg）；
  `make_enemy/wild_pack/bandit_ambush/fixed_fight/tower_fight/arena_fight/sanitize_encounter`。

## 地图

- `FieldMap`（scripts/field_map.gd）：`solid_chars`（子类可改）、`BATTLE_RANGE=56`、`BATTLE_REARM=110`；
  负责寻路网格、点击寻路、靠近开战 `_start_battle`、结算 `_on_battle_finished`、力竭 `respawn`、队友跟随、相机、飘花。
  进场时统一触发 `Game.quest_event("reach", map_id())`。
  任务目标：`quest_target()` → `_find_target(kind, id)`（npc/mob/portal），目标不在本图时指向通往 `Game.zone_of_target()` 的传送口；
  `start_extra_battle(enc, on_done)` 给试炼塔/擂台用。
- `village.gd`（青石村，48×36）：序章阶段机、招募、恶徒据点。
- `wild.gd`（苍狼岭，56×40）：读 `data/wild_spawns.txt` 生成 `Monster`，区域提示。
- `zone.gd`（邯郸城 / 黑风寨 / 云梦泽 / 太虚雪峰 / 机关城）：运行时按 `data/zones/<id>.json` 摆
  `points`(出生点) / `props` / `signs` / `npcs` / `portals` / `monsters` / `areas`(区域名) / `glows`。
- 物件：`Interactable`(StaticBody2D) ← `NPC`（`npc_id`；序章 NPC 走老台词，序章后 `_plan()`：复命 → 任务目标是我 → 给我领任务 →
  `SERVICES` 服务 → `IDLE_LINES` 闲聊）、`Portal`（`to_map/to_spawn`；老场景只写 `target_scene` 时自动补出 `to_map`）、
  `TalkProp`（`service`：bounty/tower/arena）、`Campfire`、`Dummy`。
- 敌人：`Mob`(CharacterBody2D，组 "enemy"；roam/aggro/respawn_delay/is_dead/armed；玩家站在老窝 140 像素内不重生)
  ← `Monster`(kind/level，`species()` 给出任务用的物种)、`Bandit`。
- `Pathfinder`：AStarGrid2D，32px 格；`setup/block_cell/unblock_cell/world_to_cell/cell_to_world/is_solid/nearest_free/
  nearest_free_near/find_path/smooth/line_clear`。

## 战斗 BattleUI 2.0（scripts/ui/battle_ui.gd）

- `open(enc) -> bool`；`signal finished(result, info)`（win/lose/surrender）；实例字段 `rng_seed`（非 0 时随机数固定，自检用）。
- 指令：攻击 / 武技（子菜单）/ 丹药（子菜单）/ 防御 / 投降；数字键 1–6 选，A 自动，F 二倍速；每回合限时 30 秒。
- 状态：poison/burn/stun/atk_up/atk_down/def_up/def_down/spd_up/taunt/shield/regen；头目对负面状态抗性 ×0.5。
- 伤害 = 武力 × 倍率 × 100 / (100 + 防御) ± 10%，暴击 ×1.5；防御姿态受伤减半并回 10% 法力；普攻回 6 法力。
- 敌人按 `skills` 的 chance 与法力选招；嘲讽 75% 吸引单体攻击。
- 自动战斗 AI：复活 → 治疗 → 丹药 → 增益 → 群攻 → 最强单体 → 普攻。
- 每边最多 4 人（`ALLY_SLOTS` / `ENEMY_SLOTS`）；胜利结算调 `Game.grant_reward` 并对每个敌人 `Game.quest_event("kill", species)`。

## 界面

- `UI`（scripts/ui/ui.gd）：配色、字体与控件工厂（label/plaque/chip/button/bar/avatar/slot/gem…）。
- `PanelBase`（scripts/ui/panel_base.gd）：暗底 + 羊皮纸 + 牌匾标题 + 关闭按钮，打开时暂停场景；
  子类实现 `title()/_build(body)/_on_open(arg)/refresh()`。
- 面板：`PartyUI`（名单 / 加点 / 装备 / 武技 / 上阵与排序）、`BagUI`（装备 / 丹药 / 材料 / 宝石四页：穿戴、强化、镶嵌、合成、使用、出售）、
  `QuestUI`（主线 / 支线 / 悬赏，追踪）、`WorldMapUI`（地图列表 + 传送）、`ChallengeUI`（试炼塔 15 层 + 擂台 3 档）、`ShopUI`（按 `Items.SHOPS` 的货架）。
- `Hud`：左上追踪任务、右上铜钱/药品、右下队伍头像 + 血蓝条、底部居中功能选项条、交互提示、toast、区域标题、任务箭头、对话框；
  `open_bag/open_quests/open_world_map/open_tower/open_arena/open_shop/show_reward/show_defeat`，`_panels` 同一时间只开一个。

## 素材与工具

- 美术：`assets/art/characters/{faces 96×96, portraits 高 220, sprites 显示 2 倍}`、`backgrounds`(1280×720)、`props`、
  `tiles/{village,wild,zone}_tileset.png`、`fx`、`ui`。`tools/import_art.py` 把原图（`tools/src/art/`）抠图加工入库。
- 音频：`assets/audio`（9 首 BGM + 环境声 + 13 音效），`python3 tools/gen_audio.py` 全部用 numpy 合成。
- 地图生成：`python3 tools/gen_world.py`（村）、`gen_wild.py`（苍狼岭）、`gen_zone_art.py`（新瓦片与道具）、
  `gen_zones.py`（五张新地图；带可达性校验与"入口净空"规则：野兽离出生点/传送口/NPC 至少 10 格）；
  然后 `godot --headless --path . --script res://tools/build_world.gd` 生成瓦片集与 `scenes/*_map.tscn`。
- 自检（tools/dev/）：
  - `check_scripts.tscn`：全部脚本能解析 + 数据表校验。
  - `shot_runner.tscn`：启动界面 → 序章 → 新手村，截图。
  - `zone_runner.tscn`：五张新地图逐张加载、面板、对话、头目战，截图（`WUXIA_SHOTS=<目录>`）。
  - `story_bot.tscn`：从新游戏自动打主线到结局（`-- --speed=8 --side=1`），用来验证任务链、估算时长、观察等级曲线。
  - 无显示器时：`WUXIA_SHOTS=<目录> xvfb-run -a -s "-screen 0 1280x720x24" godot --audio-driver Dummy --path . <场景>`。

## 数值

- 升级经验 `35 × 等级^1.8` 是按机器人实测的各章经验收入标定的：苍狼岭打完约 7 级、黑风寨 11、云梦泽 15、雪峰 19、机关城 23，
  与 `Maps.ZONES[].level` 的区间一致。老曲线（30 × 等级）下队伍会高出十几级，战斗没有压力。
- 改敌人经验、任务经验或队伍人数后，要重跑 `story_bot` 复核等级与胜率。
