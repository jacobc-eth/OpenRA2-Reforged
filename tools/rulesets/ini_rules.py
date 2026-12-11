"""Converts Red Alert 2 / Yuri's Revenge INI rules (rules.ini, rulesmd.ini) into miniyaml-like Nodes with the
same field layout and conversions OpenRA's official Red Alert 2 mod uses (HP = Strength, Speed x 15, Sight
cells, Range cells, ReloadDelay = ROF, raw Damage, Versus from the warhead's Verses).

Only used by gen_rulesets.py on the developer's machine to fill gaps of the official mod and to apply Yuri's
Revenge's changes; the INI files themselves are never shipped.
"""
from collections import OrderedDict
from miniyaml import Node

ARMORS = ["None", "Flak", "Plate", "Light", "Medium", "Heavy", "Wood", "Steel", "Concrete", "Drone", "Rocket"]
INI_ARMOR = {"none": "None", "flak": "Flak", "plate": "Plate", "light": "Light", "medium": "Medium",
	"heavy": "Heavy", "wood": "Wood", "steel": "Steel", "concrete": "Concrete", "special_1": "Drone",
	"special_2": "Rocket"}


def load_ini(path):
	d, cur = {}, None
	with open(path, errors="replace") as f:
		for line in f:
			line = line.split(";")[0].strip()
			if not line:
				continue
			if line.startswith("[") and "]" in line:
				cur = line[1:line.index("]")].upper()
				d.setdefault(cur, {})
				continue
			if "=" in line and cur:
				k, _, v = line.partition("=")
				d[cur][k.strip()] = v.strip()
	return d


def wdist(v):
	f = float(v)
	c = int(f)
	r = int(round((f - c) * 1024))
	if r == 1024:
		c, r = c + 1, 0
	return f"{c}c{r}"


def leaf(tree, path, value):
	n = tree
	parts = path.split("/")
	for p in parts[:-1]:
		n = n.children.setdefault(p, Node(""))
	n.children[parts[-1]] = Node(str(value))


class IniRules:
	def __init__(self, path):
		self.d = load_ini(path)
		types = set()
		for sec in ("INFANTRYTYPES", "VEHICLETYPES", "AIRCRAFTTYPES", "BUILDINGTYPES"):
			types |= {v.upper() for v in self.d.get(sec, {}).values()}
		self.types = types
		self.aircraft = {v.upper() for v in self.d.get("AIRCRAFTTYPES", {}).values()}

	def section(self, name):
		return self.d.get(name.upper())

	def buildable(self):
		out = set()
		for n in self.types:
			s = self.d.get(n, {})
			try:
				if int(s.get("TechLevel", "-1")) >= 0:
					out.add(n.lower())
			except ValueError:
				pass
		return out

	def weapon_names(self, name):
		s = self.section(name) or {}
		return {k: s[k] for k in ("Primary", "Secondary", "ElitePrimary", "EliteSecondary") if s.get(k)}

	def actor(self, name):
		s = self.section(name)
		if s is None:
			return None
		n = Node("")
		if s.get("Strength"):
			leaf(n, "Health/HP", int(s["Strength"]))
		if s.get("Cost"):
			leaf(n, "Valued/Cost", int(s["Cost"]))
		if s.get("Speed") and name.upper() in self.types and "BUILDINGTYPES" not in self._which(name):
			t = "Aircraft" if name.upper() in self.aircraft else "Mobile"
			leaf(n, t + "/Speed", int(round(float(s["Speed"]) * 15)))
		if s.get("Sight"):
			leaf(n, "RevealsShroud/Range", f"{int(s['Sight'])}c0")
		if s.get("Armor"):
			leaf(n, "Armor/Type", INI_ARMOR.get(s["Armor"].lower(), s["Armor"]))
		if s.get("Power"):
			leaf(n, "Power/Amount", int(s["Power"]))
		return n

	def _which(self, name):
		return [sec for sec in ("INFANTRYTYPES", "VEHICLETYPES", "AIRCRAFTTYPES", "BUILDINGTYPES")
			if name.upper() in {v.upper() for v in self.d.get(sec, {}).values()}]

	def weapon(self, name):
		w = self.section(name)
		if w is None or not w.get("Damage"):
			return None
		n = Node("")
		if w.get("ROF"):
			leaf(n, "ReloadDelay", int(w["ROF"]))
		if w.get("Range"):
			leaf(n, "Range", wdist(w["Range"]))
		if w.get("Burst") and int(w["Burst"]) > 1:
			leaf(n, "Burst", int(w["Burst"]))
		wh = Node("SpreadDamage")
		wh.children["Damage"] = Node(str(int(w["Damage"])))
		whs = self.section(w.get("Warhead", "")) or {}
		if whs.get("CellSpread"):
			wh.children["Spread"] = Node(str(max(64, int(float(whs["CellSpread"]) * 1024)) // 2))
		if whs.get("Verses"):
			vs = Node("")
			for a, v in zip(ARMORS, whs["Verses"].split(",")):
				vs.children[a] = Node(str(int(float(v.strip().rstrip("%")))))
			wh.children["Versus"] = vs
		n.children["Warhead@1Dam"] = wh
		return n

	def same_weapon(self, other, name):
		a, b = self.section(name), other.section(name)
		if a is None or b is None:
			return False
		keys = ("ROF", "Range", "Damage", "Burst", "Warhead")
		if any(a.get(k) != b.get(k) for k in keys):
			return False
		wa, wb = self.section(a.get("Warhead", "")) or {}, other.section(b.get("Warhead", "")) or {}
		return wa.get("Verses") == wb.get("Verses") and wa.get("CellSpread") == wb.get("CellSpread")

	def same_actor(self, other, name):
		a, b = self.section(name), other.section(name)
		if a is None or b is None:
			return False
		keys = ("Strength", "Cost", "Speed", "Sight", "Armor", "Power", "Primary", "Secondary", "ElitePrimary",
			"EliteSecondary")
		if any(a.get(k) != b.get(k) for k in keys):
			return False
		return all(self.same_weapon(other, w) for w in self.weapon_names(name).values())
