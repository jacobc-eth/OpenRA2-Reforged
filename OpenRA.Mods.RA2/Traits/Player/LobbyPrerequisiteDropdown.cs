#region Copyright & License Information
/*
 * Copyright (c) The OpenRA Developers and Contributors
 * This file is part of OpenRA, which is free software. It is made
 * available to you under the terms of the GNU General Public License
 * as published by the Free Software Foundation, either version 3 of
 * the License, or (at your option) any later version. For more
 * information, see COPYING.
 */
#endregion

using System.Collections.Generic;
using System.Linq;
using OpenRA.Mods.Common.Traits;
using OpenRA.Traits;

namespace OpenRA.Mods.RA2.Traits
{
	[TraitLocation(SystemActors.Player)]
	[Desc("A lobby dropdown that grants prerequisites to all players depending on the selected value.",
		"Each value grants the prerequisite `<PrerequisitePrefix><value>` plus the ones listed in `Grants`.")]
	public class LobbyPrerequisiteDropdownInfo : TraitInfo, ILobbyOptions, ITechTreePrerequisiteInfo
	{
		[FieldLoader.Require]
		[Desc("Internal id for this option.")]
		public readonly string ID = null;

		[FluentReference]
		[FieldLoader.Require]
		[Desc("Display name for this option.")]
		public readonly string Label = null;

		[FluentReference]
		[Desc("Description for this option.")]
		public readonly string Description = null;

		[FieldLoader.Require]
		[FluentReference(dictionaryReference: LintDictionaryReference.Values)]
		[Desc("Option values (keys) and their display names (values).")]
		public readonly Dictionary<string, string> Values = null;

		[FieldLoader.Require]
		[Desc("Default value.")]
		public readonly string Default = null;

		[Desc("Extra prerequisites per value (comma separated).")]
		public readonly Dictionary<string, string> Grants = [];

		[Desc("Prefix of the prerequisite every value grants.")]
		public readonly string PrerequisitePrefix = "";

		[Desc("Prevent the option from being changed from its default value.")]
		public readonly bool Locked = false;

		[Desc("Display the option in the lobby.")]
		public readonly bool Visible = true;

		[Desc("Display order for the option in the lobby.")]
		public readonly int DisplayOrder = 0;

		public IEnumerable<string> PrerequisitesFor(string value)
		{
			yield return PrerequisitePrefix + value;
			if (Grants.TryGetValue(value, out var extra))
				foreach (var p in extra.Split(',').Select(p => p.Trim()).Where(p => p.Length > 0))
					yield return p;
		}

		IEnumerable<string> ITechTreePrerequisiteInfo.Prerequisites(ActorInfo info)
		{
			return Values.Keys.SelectMany(PrerequisitesFor).Distinct();
		}

		IEnumerable<LobbyOption> ILobbyOptions.LobbyOptions(MapPreview map)
		{
			yield return new LobbyOption(map, ID, Label, Description, Visible, DisplayOrder,
				Values, Default, Locked);
		}

		public override object Create(ActorInitializer init) { return new LobbyPrerequisiteDropdown(this); }
	}

	public class LobbyPrerequisiteDropdown : INotifyCreated, ITechTreePrerequisite
	{
		readonly LobbyPrerequisiteDropdownInfo info;
		string[] prerequisites = [];

		public LobbyPrerequisiteDropdown(LobbyPrerequisiteDropdownInfo info)
		{
			this.info = info;
		}

		void INotifyCreated.Created(Actor self)
		{
			var value = self.World.LobbyInfo.GlobalSettings.OptionOrDefault(info.ID, info.Default);
			if (!info.Values.ContainsKey(value))
				value = info.Default;

			prerequisites = info.PrerequisitesFor(value).ToArray();
		}

		IEnumerable<string> ITechTreePrerequisite.ProvidesPrerequisites => prerequisites;
	}

	[TraitLocation(SystemActors.Player)]
	[Desc("Grants a prerequisite to players of the given factions when a lobby dropdown has one of the given values.")]
	public class LobbyOptionFactionPrerequisiteInfo : TraitInfo, ITechTreePrerequisiteInfo
	{
		[FieldLoader.Require]
		[Desc("ID of the lobby option.")]
		public readonly string Option = null;

		[Desc("Default value of the option. Defaults to the default of the LobbyPrerequisiteDropdown with this ID.")]
		public readonly string Default = null;

		[FieldLoader.Require]
		[Desc("Option values that grant the prerequisite.")]
		public readonly HashSet<string> Values = [];

		[Desc("Factions (internal names) that get the prerequisite. Empty means all.")]
		public readonly HashSet<string> Factions = [];

		[FieldLoader.Require]
		public readonly string Prerequisite = null;

		IEnumerable<string> ITechTreePrerequisiteInfo.Prerequisites(ActorInfo info) { yield return Prerequisite; }

		public override object Create(ActorInitializer init) { return new LobbyOptionFactionPrerequisite(this); }
	}

	public class LobbyOptionFactionPrerequisite : INotifyCreated, ITechTreePrerequisite
	{
		readonly LobbyOptionFactionPrerequisiteInfo info;
		string[] prerequisites = [];

		public LobbyOptionFactionPrerequisite(LobbyOptionFactionPrerequisiteInfo info)
		{
			this.info = info;
		}

		void INotifyCreated.Created(Actor self)
		{
			var def = info.Default ?? self.Info.TraitInfos<LobbyPrerequisiteDropdownInfo>()
				.FirstOrDefault(i => i.ID == info.Option)?.Default;
			var value = self.World.LobbyInfo.GlobalSettings.OptionOrDefault(info.Option, def);
			var faction = self.Owner.Faction.InternalName;
			if (info.Values.Contains(value) && (info.Factions.Count == 0 || info.Factions.Contains(faction)))
				prerequisites = [info.Prerequisite];
		}

		IEnumerable<string> ITechTreePrerequisite.ProvidesPrerequisites => prerequisites;
	}
}
