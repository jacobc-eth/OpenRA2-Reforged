#!/usr/bin/env python3
"""Generates the Classic RA2 / Classic Yuri's Revenge rule overlays for OpenRA2 Reforged.

Lobby option "Ruleset" (LobbyPrerequisiteDropdown in rules/player.yaml) grants `ruleset.<value>`:
  rv            Romanov's Vengeance (no overlay active)
  classic-ra2   ruleset.classic                     -> actor condition ruleset-classic
  classic-yr    ruleset.classic + classic.yr-rules  -> conditions ruleset-classic and ruleset-classic-yr
Psi-Corps factions also get classic.yr-rules in Classic RA2 (RA2 had no Yuri faction; they play YR's).

Outputs (both GENERATED, don't edit by hand):
  mods/rv/rules/rulesets.yaml    per-actor overlays: damage/speed/sight/cost multipliers, armour, classic
                                 armaments, and availability of units the classic games didn't have
  mods/rv/weapons/classic.yaml   classic weapon variants (inherit RV's weapon for visuals, classic numbers)

Sources: classic RA2 numbers from OpenRA's official Red Alert 2 mod (github.com/OpenRA/ra2, GPLv3); units
it lacks (V3 Launcher, Dreadnought) and Yuri's Revenge's changes/additions converted from rules.ini /
rulesmd.ini with the official mod's conversions (ini_rules.py). The unit lists come from the INIs.
RV uses 100x RA2's hit points and damage; classic numbers are scaled the same way.

  gen_rulesets.py RV_MOD_DIR RA2_MOD_DIR RULES_INI RULESMD_INI [--report FILE]
"""
import os
import re
import sys
from collections import OrderedDict

sys.path.insert(0, os.path.dirname(__file__))
import miniyaml  # noqa: E402
from ini_rules import IniRules  # noqa: E402

SCALE = 100

SIDE_TOKENS = {
	"Allies": "allied", "USA": "allied", "UK": "allied", "Germany": "allied", "France": "allied", "Korea": "allied",
	"Soviets": "soviet", "USSR": "soviet", "Iraq": "soviet", "Cuba": "soviet", "Libya": "soviet",
	"Yuri": "psi", "Psi": "psi", "Trans": "psi", "Moon": "psi", "Antarctica": "psi",
	"Baku": "baku", "Turkmenistan": "baku", "Tuva": "baku",
}
# INI ids of side variants that RV models as one actor.
INI_ALIASES = {"adog": "dog", "sengineer": "engineer", "yengineer": "engineer", "ydog": "dog", "yadog": "dog"}

# RV support powers that are the classic game's power under another key.
POWER_ALIASES = {"DetonateWeaponPower@WeatherStorm": "WeatherControlSupportPower@LightningStorm",
	"RA2ChronoshiftPower@chronoshift": "ChronoshiftPower@chronoshift",
	"DetonateWeaponPower@chronoAI": "ChronoshiftPower@chronoshift"}
# RV powers on RA2 buildings that the classic games had too (the official mod lacks them): keep RV's version.
POWER_KEEP = {"ParatroopersPower@paratroopers", "ProduceActorPower@SatelliteScan"}
POWER_SKIP = ("GrantConditionOnPowerState", "PowerMultiplier", "InfiltrateForSupportPower", "SupportPowerChargeBar",
	"WithSupportPower")

# Actors RV keeps but doesn't let players build that the classic games did (Queue/Prerequisites for classic;
# the gates are granted by LobbyOptionFactionPrerequisite in rules/player.yaml).
CLASSIC_UNLOCKS = {
	"dest": ("Ship.Shared, Ship.Allies", "~ship.allies, ~classic.hidden, ~techlevel.3"),
	"gadept": ("Building.Shared, Building.Allies", "~building.allies, gaweap, ~classic.hidden, ~techlevel.1"),
	"nadept": ("Building.Shared, Building.Soviets", "~building.sovietsorbaku, naweap, ~classic.hidden, ~techlevel.1"),
	"naclon": ("Building.Shared, Building.Soviets", "~building.sovietsorbaku, natech, ~classic.hidden.ra2, ~techlevel.4"),
	"napsis": ("Support.Shared, Support.Soviets", "~building.sovietsorbaku, natech, ~classic.hidden.ra2, ~techlevel.4"),
	"yuri": ("Infantry.Shared, Infantry.Soviets", "~infantry.sovietsorbaku, natech, ~classic.hidden.ra2, ~techlevel.4"),
	"garobo": ("Building.Shared, Building.Allies", "~building.allies, gaweap, ~classic.shown.yr, ~techlevel.3"),
	"nabnkr": ("Support.Shared, Support.Soviets", "~building.sovietsorbaku, nahand, ~classic.shown.yr, ~techlevel.1"),
}

C_ANY = "ruleset-classic"
C_YR = "ruleset-classic-yr"
C_RA2 = "ruleset-classic && !ruleset-classic-yr"


def mod_files(moddir, section, pkg, exclude=()):
	txt = open(os.path.join(moddir, "mod.yaml"), encoding="utf-8").read()
	m = re.search(r"^" + section + r":\n((?:\t.*\n)+)", txt, re.M)
	out = []
	for line in m.group(1).splitlines():
		v = line.strip().split("#")[0].strip()
		p, _, path = v.partition("|")
		if v and p == pkg and not any(path.endswith(e) for e in exclude):
			out.append(os.path.join(moddir, path))
	return out


def cells(r):
	if r is None:
		return None
	r = r.strip()
	if "c" in r:
		a, _, b = r.partition("c")
		return int(a or 0) * 1024 + int(b or 0)
	return int(r)


def pct(a, b):
	return int(round(100.0 * a / b))


def neg(conds):
	return " && ".join(f"!({c})" if " " in c else f"!{c}" for c in conds)


def node_set(node, path, value):
	parts = path.split("/")
	n = node
	for p in parts[:-1]:
		n = n.children.setdefault(p, miniyaml.Node(""))
	n.children[parts[-1]] = miniyaml.Node(str(value))


class Gen:
	def __init__(self, rv_dir, ra2_dir, rules_ini, rulesmd_ini):
		self.rv_dir = rv_dir
		self.rv_rule_files = mod_files(rv_dir, "Rules", "rv", ("rulesets.yaml",))
		self.RV = miniyaml.load_rules(self.rv_rule_files)
		self.RVW = miniyaml.load_rules(mod_files(rv_dir, "Weapons", "rv", ("classic.yaml",)))
		self.RA = miniyaml.load_rules(mod_files(ra2_dir, "Rules", "ra2"))
		self.RAW = miniyaml.load_rules(mod_files(ra2_dir, "Weapons", "ra2"))
		self.INI = IniRules(rules_ini)
		self.MD = IniRules(rulesmd_ini)
		self.report = []
		self.weapons = OrderedDict()  # classic weapon name -> (rv weapon, source node)
		self.blocks = OrderedDict()   # actor -> OrderedDict(key -> lines)
		self.off = {}                 # actor -> {rv trait key: [conditions under which it is replaced]}

	def log(self, msg):
		self.report.append(msg)

	def add(self, actor, key, lines):
		self.blocks.setdefault(actor, OrderedDict())[key] = [f"\t{key}:"] + lines

	def ini_name(self, ini, n):
		if ini.section(n) is not None:
			return n
		return next((k for k, v in INI_ALIASES.items() if v == n and ini.section(k) is not None), None)

	# ---------------- sources ----------------
	def ra2_actor(self, n):
		"""Classic RA2 stats: official mod, else rules.ini."""
		if n in self.RA:
			return self.RA[n], "official"
		name = self.ini_name(self.INI, n)
		a = self.INI.actor(name) if name else None
		return (a, "rules.ini") if a is not None else (None, None)

	def ra2_weapon(self, w):
		if w in self.RAW:
			return self.RAW[w]
		return self.INI.weapon(w)

	def yr_weapon(self, w):
		"""Classic YR weapon: the classic RA2 weapon with only the fields Yuri's Revenge changed replaced."""
		if self.MD.section(w) is None:
			return None
		base = self.ra2_weapon(w) if self.INI.section(w) is not None else None
		if base is None:
			return self.MD.weapon(w)
		if self.MD.same_weapon(self.INI, w):
			return base
		ra, md = self.INI.weapon(w), self.MD.weapon(w)
		if ra is None or md is None:
			return md or base
		out = base.copy()
		for key in ("ReloadDelay", "Range", "Burst"):
			if ra.get(key) != md.get(key) and md.get(key) is not None:
				node_set(out, key, md.get(key))
		dmg_keys = [k for k, v in miniyaml.traits(out, "Warhead") if v.get("Damage") is not None]
		if dmg_keys:
			wk = dmg_keys[0]
			rwh, mwh = ra.children["Warhead@1Dam"], md.children["Warhead@1Dam"]
			if rwh.get("Damage") != mwh.get("Damage"):
				node_set(out, wk + "/Damage", mwh.get("Damage"))
			if rwh.get("Spread") != mwh.get("Spread") and mwh.get("Spread") is not None:
				node_set(out, wk + "/Spread", mwh.get("Spread"))
			rv_, mv = rwh.children.get("Versus"), mwh.children.get("Versus")
			if mv is not None and (rv_ is None or any(rv_.get(a) != mv.get(a) for a in mv.children)):
				out.children[wk].children["Versus"] = mv.copy()
		return out

	def yr_actor(self, n):
		"""Classic YR stats if they differ from classic RA2 (or the unit is YR-only), else None."""
		name = self.ini_name(self.MD, n)
		if name is None:
			return None
		if self.INI.section(name) is not None and self.MD.same_actor(self.INI, name):
			return None
		base, _ = self.ra2_actor(n)
		a = base.copy() if base is not None else miniyaml.Node("")
		md = self.MD.actor(name)
		ra = self.INI.actor(name) if self.INI.section(name) is not None else None
		for path in ("Health/HP", "Valued/Cost", "Mobile/Speed", "Aircraft/Speed", "RevealsShroud/Range",
				"Armor/Type", "Power/Amount"):
			v = md.get(path)
			if v is not None and (ra is None or ra.get(path) != v):
				node_set(a, path, v)
		return a

	# ---------------- weapons ----------------
	def classic_weapon(self, rv_name, src, prefix):
		if src is None or rv_name not in self.RVW:
			return None
		name = prefix + "." + rv_name
		self.weapons[name] = (rv_name, src)
		return name

	def weapon_yaml(self, name, rv_name, src):
		rv = self.RVW[rv_name]
		out = [f"{name}:", f"\tInherits: {rv_name}"]
		for key in ("ReloadDelay", "Range", "MinRange", "Burst", "BurstDelays"):
			v = src.get(key)
			if v is not None and v != rv.get(key):
				out.append(f"\t{key}: {v}")
		rv_wh = dict(miniyaml.traits(rv, "Warhead"))
		src_wh = dict(miniyaml.traits(src, "Warhead"))
		used = set()
		for k, w in src_wh.items():
			dmg = w.get("Damage")
			if dmg is None:
				continue
			rk = k if k in rv_wh and rv_wh[k].get("Damage") is not None else None
			if rk is None:
				cand = [x for x, rw in rv_wh.items() if rw.get("Damage") is not None and x not in used]
				rk = cand[0] if cand else None
			if rk is None:
				self.log(f"weapon {name}: no RV damage warhead for {k}; damage not applied")
				continue
			used.add(rk)
			out += [f"\t{rk}:", f"\t\tDamage: {int(dmg) * SCALE}"]
			if w.get("Spread") is not None:
				out.append(f"\t\tSpread: {w.get('Spread')}")
			vs = w.children.get("Versus")
			if vs is not None:
				out.append("\t\tVersus:")
				for a in vs.children:
					out.append(f"\t\t\t{a}: {vs.children[a].value}")
				rv_vs = rv_wh[rk].children.get("Versus")
				for a in (rv_vs.children if rv_vs is not None else []):
					if a not in vs.children:
						out.append(f"\t\t\t{a}: 100")
		for rk, rw in rv_wh.items():
			if rk in used:
				continue
			# RV-only effects with gameplay impact (extra damage, granted conditions) don't exist in classic.
			if rw.get("Damage") is not None or rw.value == "GrantExternalCondition":
				out.append(f"\t-{rk}:")
		return out

	# ---------------- actor overlays ----------------
	def overlay(self, n, src, cond, tag, prefix, weapon_of, src_arms):
		rv = self.RV[n]
		rv_hp, c_hp = rv.get("Health/HP"), src.get("Health/HP")
		if rv_hp and c_hp and int(c_hp) > 0:
			m = pct(int(rv_hp), int(c_hp) * SCALE)
			if m < 20 or m > 500:
				# RV models this actor on another scale or with a special mechanic (e.g. FLAMEGUY burns down
				# through its own small HP): a multiplier this far from 100% would break it.
				self.log(f"{n}: classic HP multiplier {m}% skipped")
			elif m != 100:
				self.add(n, f"DamageMultiplier@{tag}-hp", [f"\t\tModifier: {m}", f"\t\tRequiresCondition: {cond}"])
		for t in ("Mobile", "Aircraft"):
			rs, cs = rv.get(t + "/Speed"), src.get(t + "/Speed")
			if rs and cs and int(rs) > 0 and int(rs) != int(cs):
				self.add(n, f"SpeedMultiplier@{tag}", [f"\t\tModifier: {pct(int(cs), int(rs))}",
					f"\t\tRequiresCondition: {cond}"])
				break
		rr = [v.get("Range") for k, v in miniyaml.traits(rv, "RevealsShroud") if not v.get("RequiresCondition")]
		cr = [v.get("Range") for k, v in miniyaml.traits(src, "RevealsShroud") if not v.get("RequiresCondition")]
		if rr and cr and rr[0] and cr[0] and cells(rr[0]) > 0 and cells(rr[0]) != cells(cr[0]):
			self.add(n, f"RevealsShroudMultiplier@{tag}", [f"\t\tModifier: {pct(cells(cr[0]), cells(rr[0]))}",
				f"\t\tRequiresCondition: {cond}"])
		ra = [(k, v.get("Type")) for k, v in miniyaml.traits(rv, "Armor")]
		ca = [v.get("Type") for k, v in miniyaml.traits(src, "Armor")]
		if ra and ca and ca[0] and all(t != ca[0] for _, t in ra):
			req = miniyaml.traits(rv, "Armor")[0][1].get("RequiresCondition")
			self.add(n, f"Armor@{tag}", [f"\t\tType: {ca[0]}",
				f"\t\tRequiresCondition: ({cond}) && ({req})" if req else f"\t\tRequiresCondition: {cond}"])
			for k, _ in ra:
				self.off.setdefault(n, {}).setdefault(k, []).append(cond)
		rp = [(k, v.get("Amount")) for k, v in miniyaml.traits(rv, "Power")]
		cp = [v.get("Amount") for k, v in miniyaml.traits(src, "Power")]
		if len(rp) == 1 and cp and rp[0][1] and cp[0] and int(rp[0][1]) != int(cp[0]):
			req = rv.children[rp[0][0]].get("RequiresCondition")
			self.add(n, f"Power@{tag}", [f"\t\tAmount: {cp[0]}",
				f"\t\tRequiresCondition: ({cond}) && ({req})" if req else f"\t\tRequiresCondition: {cond}"])
			self.off.setdefault(n, {}).setdefault(rp[0][0], []).append(cond)
		for k, v in miniyaml.traits(rv, "Armament"):
			w = v.get("Weapon")
			base = re.sub(r"\d+$", "", k)
			if k not in src_arms and base != k and src_arms.get(base):
				# RV's second barrel of a weapon classic fires once: off in classic.
				self.off.setdefault(n, {}).setdefault(k, []).append(cond)
				continue
			src_w = src_arms.get(k) or w
			cw = self.classic_weapon(w, weapon_of(src_w), prefix)
			if cw is None:
				continue
			self.off.setdefault(n, {}).setdefault(k, []).append(cond)
			req = v.get("RequiresCondition")
			lines = []
			for fk, fv in v.children.items():
				if fk in ("RequiresCondition", "Weapon"):
					continue
				lines.append(f"\t\t{fk}: {fv.value}")
				for sk, sv in fv.children.items():
					lines.append(f"\t\t\t{sk}: {sv.value}")
			lines += [f"\t\tWeapon: {cw}", f"\t\tRequiresCondition: ({cond}) && ({req})" if req else
				f"\t\tRequiresCondition: {cond}"]
			key = f"{k}-{tag}" if "@" in k else f"{k}@{tag}"
			self.add(n, key, lines)

	@staticmethod
	def node_lines(node, depth):
		out = []
		for k, v in node.children.items():
			out.append("\t" * depth + f"{k}: {v.value}".rstrip())
			out += Gen.node_lines(v, depth + 1)
		return out

	def powers(self, n, src, cond, tag, prefix, weapon_of):
		"""Support powers: classic charge times (and the nuke's classic payload); RV-only powers off."""
		rv = self.RV[n]
		for k, v in list(rv.children.items()):
			cls = k.split("@")[0]
			if not (cls.endswith("Power") or cls.endswith("PowerRV")) or cls == "Power" or cls.startswith(POWER_SKIP):
				continue
			ck = k if k in src.children else POWER_ALIASES.get(k)
			cv = src.children.get(ck) if ck else None
			if cv is None:
				if k in POWER_KEEP or n.lower() == "player":
					continue
				self.off.setdefault(n, {}).setdefault(k, []).append(cond)
				self.log(f"{n}/{k}: RV-only support power, off in classic")
				continue
			charge = cv.get("ChargeInterval")
			weapons = v.children.get("MissileWeapons")
			if (charge is None or charge == v.get("ChargeInterval")) and weapons is None:
				continue
			copy = v.copy()
			if charge is not None:
				copy.children["ChargeInterval"] = miniyaml.Node(charge)
			if weapons is not None:
				for wk, wv in weapons.children.items():
					cw = self.classic_weapon(wv.value, weapon_of(wv.value), prefix)
					if cw:
						wv.value = cw
						copy.children["MissileWeapons"].children[wk] = miniyaml.Node(cw)
			req = v.get("RequiresCondition")
			copy.children.pop("RequiresCondition", None)
			lines = self.node_lines(copy, 2)
			lines.append(f"\t\tRequiresCondition: ({cond}) && ({req})" if req else f"\t\tRequiresCondition: {cond}")
			key = f"{k}-{tag}" if "@" in k else f"{k}@{tag}"
			# Keep the original order name so hotkeys, AI and the power's UI behave the same.
			if v.get("OrderName") is None:
				lines.append(f"\t\tOrderName: {k}")
			self.add(n, key, lines)
			self.off.setdefault(n, {}).setdefault(k, []).append(cond)

	def cost(self, n, src, prereq, tag):
		rc, cc = self.RV[n].get("Valued/Cost"), src.get("Valued/Cost")
		if self.is_buildable(self.RV[n]) and rc and cc and int(rc) > 0 and int(rc) != int(cc):
			m = pct(int(cc), int(rc))
			self.add(n, f"ProductionCostMultiplier@{tag}", [f"\t\tMultiplier: {m}", f"\t\tPrerequisites: {prereq}"])
			self.add(n, f"ProductionTimeMultiplier@{tag}", [f"\t\tMultiplier: {m}", f"\t\tPrerequisites: {prereq}"])

	def is_buildable(self, a):
		return a.children.get("Buildable") is not None and bool(a.get("Buildable/Queue"))

	def is_buildable_for_player(self, a):
		sides, q = self.side_of(a)
		return bool(sides) and not any(t in q for t in ("Unused", "Civilian", "Debug"))

	def side_of(self, a):
		q = a.get("Buildable/Queue") or ""
		sides = {SIDE_TOKENS.get(t.split(".", 1)[1]) for t in re.split(r"[ ,]+", q) if "." in t}
		sides.discard(None)
		return sides, q

	def ini_arms(self, ini, n, ini_name):
		"""INI Primary/ElitePrimary -> RV armament keys (by the RV armament's weapon name)."""
		names = {v.lower(): v for v in ini.weapon_names(ini_name).values()}
		out = {}
		for k, v in miniyaml.traits(self.RV[n], "Armament"):
			w = v.get("Weapon") or ""
			if w.lower() in names:
				out[k] = names[w.lower()]
		return out

	def run(self):
		ra2_list = {INI_ALIASES.get(n, n) for n in self.INI.buildable()}
		yr_list = {INI_ALIASES.get(n, n) for n in self.MD.buildable()}
		yr_only = yr_list - ra2_list
		actors = [n for n in self.RV if not n.startswith("^")]

		yr_src = {n: self.yr_actor(n) for n in actors}
		yr_overlaid = {n for n, s in yr_src.items() if s is not None}
		for n in actors:
			src, origin = self.ra2_actor(n)
			if src is None or not (n in self.RA or n in ra2_list):
				continue
			cond = C_RA2 if n in yr_overlaid else C_ANY
			if origin == "official":
				arms = {k: v.get("Weapon") for k, v in miniyaml.traits(src, "Armament")}
			else:
				arms = self.ini_arms(self.INI, n, self.ini_name(self.INI, n))
				self.log(f"{n}: classic RA2 stats from rules.ini (not in the official mod)")
			self.overlay(n, src, cond, "classic", "ClassicRA2", self.ra2_weapon, arms)
			if origin == "official":
				self.powers(n, src, C_ANY, "classic", "ClassicRA2", self.ra2_weapon)
			self.cost(n, src, "ruleset.classic, !classic.yr-rules" if n in yr_overlaid else "ruleset.classic", "classic")
		for n in sorted(yr_overlaid):
			arms = self.ini_arms(self.MD, n, self.ini_name(self.MD, n))
			self.overlay(n, yr_src[n], C_YR, "classic-yr", "ClassicYR", self.yr_weapon, arms)
			self.cost(n, yr_src[n], "classic.yr-rules", "classic-yr")

		for n, keys in self.off.items():
			for k, conds in keys.items():
				req = self.RV[n].children[k].get("RequiresCondition")
				off = neg(sorted(set(conds)))
				self.add(n, k, [f"\t\tRequiresCondition: {off} && ({req})" if req else f"\t\tRequiresCondition: {off}"])

		for n in list(self.blocks):
			grants = OrderedDict()
			grants["GrantConditionOnPrerequisite@ruleset-classic"] = ["\t\tCondition: ruleset-classic",
				"\t\tPrerequisites: ruleset.classic"]
			if any("ruleset-classic-yr" in l for b in self.blocks[n].values() for l in b):
				grants["GrantConditionOnPrerequisite@ruleset-classic-yr"] = ["\t\tCondition: ruleset-classic-yr",
					"\t\tPrerequisites: classic.yr-rules"]
			merged = OrderedDict((k, [f"\t{k}:"] + v) for k, v in grants.items())
			merged.update(self.blocks[n])
			self.blocks[n] = merged

		hidden = {"classic.hidden": [], "classic.hidden.ra2": [], "classic.hidden.psi": []}
		for n in actors:
			a = self.RV[n]
			if not self.is_buildable(a):
				continue
			sides, q = self.side_of(a)
			if not sides or any(t in q for t in ("Debug", "Unused", "Civilian", "Tech")) or sides <= {"baku"}:
				continue
			if sides <= {"psi"}:
				gate = None if n in yr_list else "classic.hidden.psi"
			elif n in ra2_list:
				gate = None
			elif n in yr_only:
				gate = "classic.hidden.ra2"
			else:
				gate = "classic.hidden"
			if gate is None:
				continue
			prereq = a.get("Buildable/Prerequisites") or ""
			self.add(n, "Buildable", [f"\t\tPrerequisites: {prereq + ', ' if prereq else ''}!{gate}"])
			hidden[gate].append(n)

		for n, (queue, prereq) in CLASSIC_UNLOCKS.items():
			if n in self.RV and not self.is_buildable_for_player(self.RV[n]):
				self.add(n, "Buildable", [f"\t\tQueue: {queue}", f"\t\tPrerequisites: {prereq}"])
				self.log(f"{n}: buildable in classic ({prereq})")

		self.fix_inheritance()
		for gname, lst in hidden.items():
			self.log(f"{gname}: {len(lst)} buildables: {' '.join(sorted(lst))}")
		self.log(f"overlaid actors: {len(self.blocks)}, classic weapons: {len(self.weapons)}, "
			f"YR overlays: {len(yr_overlaid)}")

	def fix_inheritance(self):
		"""Overlays on an actor are inherited by actors that inherit from it, whose own traits may differ. Make
		every descendant explicit: remove inherited overlay keys it doesn't have, restore conditions changed
		upstream."""
		raw = miniyaml.load_raw(self.rv_rule_files)
		present = {}

		def parents(n):
			node = raw.get(n)
			return [] if node is None else [v.value for k, v in node.children.items()
				if k == "Inherits" or k.startswith("Inherits@")]

		def effective(n, stack=()):
			if n in present:
				return present[n]
			eff = {}
			for p in parents(n):
				if p not in stack:
					eff.update(effective(p, stack + (n,)))
			mine = self.blocks.get(n, OrderedDict())
			if n in self.RV:
				for key, src in list(eff.items()):
					if key in mine or key == "Buildable":
						continue
					blk = self.blocks[src][key]
					if key in self.RV[n].children and len(blk) == 2 and blk[1].strip().startswith("RequiresCondition:"):
						req = self.RV[n].children[key].get("RequiresCondition")
						self.add(n, key, [f"\t\tRequiresCondition: {req}" if req else "\t\tRequiresCondition: true"])
					elif key not in self.RV[n].children:
						# RV removes it itself (-Key): the inherited overlay goes with it.
						if raw.get(n) is None or ("-" + key) not in raw[n].children:
							self.blocks.setdefault(n, OrderedDict())["-" + key] = [f"\t-{key}:"]
						eff.pop(key)
			for key in self.blocks.get(n, {}):
				if key != "Buildable" and not key.startswith("-"):
					eff[key] = n
			present[n] = eff
			return eff

		for n in list(raw):
			effective(n)

	def write(self):
		head = ["# GENERATED by rv-campaign-tools/rulesets/gen_rulesets.py - do not edit by hand.",
			"# Classic RA2: OpenRA's official Red Alert 2 mod (github.com/OpenRA/ra2, GPLv3); gaps and Yuri's Revenge",
			"# changes converted from the RA2/YR INI rules with the same conversions. RV scale: 100x HP and damage.", ""]
		rules = list(head)
		for n, blocks in self.blocks.items():
			rules.append(n + ":")
			for lines in blocks.values():
				rules += lines
			rules.append("")
		weapons = list(head)
		for name, (rv_name, src) in self.weapons.items():
			weapons += self.weapon_yaml(name, rv_name, src)
			weapons.append("")
		with open(os.path.join(self.rv_dir, "rules/rulesets.yaml"), "w") as f:
			f.write("\n".join(rules))
		with open(os.path.join(self.rv_dir, "weapons/classic.yaml"), "w") as f:
			f.write("\n".join(weapons))


if __name__ == "__main__":
	args = [a for a in sys.argv[1:] if not a.startswith("--")]
	rep = None
	if "--report" in sys.argv:
		rep = sys.argv[sys.argv.index("--report") + 1]
		args.remove(rep)
	g = Gen(*args[:4])
	g.run()
	g.write()
	if rep:
		open(rep, "w").write("\n".join(g.report) + "\n")
	print("\n".join(line[:300] for line in g.report[-5:]))
