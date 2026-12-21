using System;
using Godot;

namespace Mx5Racing;

/// <summary>
/// Loading-screen helper (ui-menus, 2026-12-19): reads a drive-surface heightfield into the adapter's shared cache
/// so the ~4.6 s file read of Vale's ground runs on a worker thread instead of freezing the loading screen.
/// Safe to call from any thread (<see cref="SimVehicleAdapter.LoadHeightfield"/> locks its cache).
/// </summary>
public partial class WorldPreload : RefCounted
{
    public static string Preload(string groundJson)
    {
        try { SimVehicleAdapter.LoadHeightfield(groundJson); return ""; }
        catch (Exception e) { return e.Message; }
    }
}
