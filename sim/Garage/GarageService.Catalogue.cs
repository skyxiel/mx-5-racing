using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

namespace Mx5.Sim.Garage;

/// <summary>One part of the Mods screen (MB §E, §H): the option, where it goes, and whether it can be fitted to this build.</summary>
/// <param name="State">fitted | available | blocked (this build refuses it) | locked (a sim model it needs is not built).</param>
/// <param name="Reasons">Plain sentences for the player; empty for fitted and available parts.</param>
public sealed record CatalogueItem(GarageCategory Slot, GarageOption Option, string State, bool IsDefault, IReadOnlyList<string> Reasons);

public sealed partial class GarageService
{
    /// <summary>Every part that exists for the selection's base, offered or not, in slot order.</summary>
    public IReadOnlyList<CatalogueItem> CatalogueFor(GarageSelection selection)
    {
        var before = Check(selection);
        var items = new List<CatalogueItem>();
        foreach (var slot in Categories.Where(c => !c.IsSetup))
        {
            var active = ActiveOption(selection, slot.Id);
            foreach (var o in slot.Options.Where(o => o.Bases.Contains(selection.BaseId)))
            {
                bool isDefault = o.IsDefaultOn(selection.BaseId);
                if (active?.Id == o.Id) { items.Add(new(slot, o, "fitted", isDefault, [])); continue; }
                if (slot.ModelRequirements.Concat(o.ModelRequirements).Any(m => !Capabilities.Contains(m)))
                {
                    items.Add(new(slot, o, "locked", isDefault, ["The simulator cannot show what this part does yet."]));
                    continue;
                }
                // Only problems this part adds count: an already illegal build must not block the part that would repair it.
                var errors = Check(Fit(selection, slot.Id, o.Id)).Except(before).ToArray();
                items.Add(new(slot, o, errors.Length == 0 ? "available" : "blocked", isDefault, errors.Select(Plain).Distinct().ToArray()));
            }
        }
        return items;
    }

    /// <summary>The selection with one option chosen. Choosing the default leaves the slot out, so stock stays stock.</summary>
    public GarageSelection Fit(GarageSelection selection, string categoryId, string optionId) =>
        _categories.TryGetValue(categoryId, out var c) && c.Options.FirstOrDefault(o => o.Id == optionId)?.IsDefaultOn(selection.BaseId) == true
            ? selection.Without(categoryId) : selection.With(categoryId, optionId);

    /// <summary>What is on the car, for drawing it: slot -> option id (defaults included), and the ride-height change in metres. Works for a refused build too.</summary>
    public (IReadOnlyDictionary<string, string> Parts, double DropFrontM, double DropRearM) LookOf(GarageSelection selection)
    {
        var on = Categories.Select(c => (c.Id, Option: ActiveOption(selection, c.Id))).Where(x => x.Option != null).ToList();
        var ids = on.Where(x => x.Option!.Component != null).Select(x => x.Option!.Component!.Id).ToHashSet(StringComparer.Ordinal);
        var used = on.Where(x => _categories[x.Id] is var c && (!c.IsSetup || IsExposed(c.ExposedBy, ids))).Select(x => x.Option!).ToList();
        var (f, r) = SuspensionSetup.RideHeightDelta(used);
        var lift = SuspensionSetup.TyreLift(used);
        return (on.ToDictionary(x => x.Id, x => x.Option!.Id), f + lift.Front, r + lift.Rear);
    }

    /// <summary>A rule's sentence in the player's words. An unknown sentence is passed on unchanged.</summary>
    public string Plain(string error)
    {
        if (error.Contains("is not Cup-legal")) return "Not allowed in Cup class.";
        if (error.Contains("not built yet")) return "The simulator cannot show what this part does yet.";
        if (Regex.Match(error, @"^'(.+)' requires a '(.+?)' component") is { Success: true } r)
            return _components.TryGetValue(r.Groups[2].Value, out var need) ? $"{NameOf(r.Groups[1].Value)} needs {need.Name}."
                : $"{NameOf(r.Groups[1].Value)} needs a part from: {r.Groups[2].Value.Split('.')[0].Replace('_', ' ')}.";
        if (Regex.Match(error, @"^'(.+)' requires one of (.+)\.$") is { Success: true } a)
            return $"{NameOf(a.Groups[1].Value)} needs one of: {string.Join(", ", a.Groups[2].Value.Split(", ").Select(NameOf))}.";
        if (Regex.Match(error, @"^'(.+)' cannot be fitted with '(.+)'") is { Success: true } x)
            return $"{NameOf(x.Groups[1].Value)} cannot be combined with {NameOf(x.Groups[2].Value)}.";
        return error.Replace("The resulting car is not valid: ", "");
    }

    private string NameOf(string componentId) => _components.TryGetValue(componentId, out var c) ? c.Name : componentId;
}
