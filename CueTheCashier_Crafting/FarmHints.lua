-- CueTheCashier Crafting: rough "where to farm" tips (0.60.0).
--
-- A first guess for common materials, written for this addon from general
-- knowledge of the game, by item name. They are rough on purpose: what
-- your own characters loot and gather (FarmList.lua) is shown first, and
-- replaces these as soon as there is any. Items not in here say "no data
-- yet" until you loot one.
-- Copyright (C) 2026 drmcfee. Licensed under the GNU GPL v3 or later; see LICENSE.
local _, ns = ...

local H = {
  -- Skinning: leather drops from skinned beasts, and leather scraps too.
  ["ruined leather scraps"] = "Skinning beasts, level 1 to 20",
  ["light leather"] = "Skinning beasts, level 1 to 15",
  ["light hide"] = "Skinning beasts, level 5 to 20 (now and then)",
  ["medium leather"] = "Skinning beasts, level 15 to 25",
  ["medium hide"] = "Skinning beasts, level 15 to 30 (now and then)",
  ["heavy leather"] = "Skinning beasts, level 25 to 35",
  ["heavy hide"] = "Skinning beasts, level 25 to 40 (now and then)",
  ["thick leather"] = "Skinning beasts, level 35 to 45",
  ["thick hide"] = "Skinning beasts, level 35 to 50 (now and then)",
  ["rugged leather"] = "Skinning beasts, level 45 and up",
  ["rugged hide"] = "Skinning beasts, level 45 and up (now and then)",
  -- Cloth: humanoids drop it (bandits, cultists, troggs and the like).
  ["linen cloth"] = "Humanoids, level 1 to 15",
  ["wool cloth"] = "Humanoids, level 15 to 30",
  ["silk cloth"] = "Humanoids, level 25 to 40",
  ["mageweave cloth"] = "Humanoids, level 35 to 50",
  ["runecloth"] = "Humanoids, level 45 and up",
  -- Mining: ore veins, and the stone that comes with them.
  ["copper ore"] = "Copper veins in starting zones (level 1 to 15)",
  ["rough stone"] = "Copper veins (level 1 to 15)",
  ["tin ore"] = "Tin veins in level 10 to 30 zones",
  ["coarse stone"] = "Tin veins (level 10 to 30)",
  ["silver ore"] = "Silver veins, rare, in level 10 to 30 zones",
  ["iron ore"] = "Iron veins in level 25 to 40 zones",
  ["heavy stone"] = "Iron veins (level 25 to 40)",
  ["gold ore"] = "Gold veins, rare, in level 25 to 45 zones",
  ["mithril ore"] = "Mithril veins in level 35 to 50 zones",
  ["solid stone"] = "Mithril veins (level 35 to 50)",
  ["truesilver ore"] = "Truesilver veins, rare, in level 40 to 55 zones",
  ["thorium ore"] = "Thorium veins in level 45 and up zones",
  ["dense stone"] = "Thorium veins (level 45 and up)",
  -- Herbalism.
  ["peacebloom"] = "Herb in starting zones (level 1 to 15)",
  ["silverleaf"] = "Herb in starting zones (level 1 to 15)",
  ["earthroot"] = "Herb in starting zones (level 1 to 15)",
  ["mageroyal"] = "Herb in level 10 to 25 zones",
  ["briarthorn"] = "Herb in level 10 to 25 zones",
  ["swiftthistle"] = "Comes with Mageroyal and Briarthorn now and then",
  ["stranglekelp"] = "Herb under water along coasts (level 15 to 35)",
  ["bruiseweed"] = "Herb in level 15 to 30 zones",
  ["wild steelbloom"] = "Herb in level 20 to 35 zones, often on hills",
  ["grave moss"] = "Herb near graveyards (level 20 to 35)",
  ["kingsblood"] = "Herb in level 20 to 40 zones",
  ["liferoot"] = "Herb by rivers and lakes (level 25 to 40)",
  ["fadeleaf"] = "Herb in level 30 to 45 zones",
  ["goldthorn"] = "Herb in level 30 to 45 zones",
  ["khadgar's whisker"] = "Herb in level 30 to 45 zones",
}

ns.FarmHints = H
