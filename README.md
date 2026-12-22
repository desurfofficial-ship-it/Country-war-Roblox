# country-war-roblox-mvp

Playable, Rojo 7+ ready Roblox v1 MVP for a Country vs. Country Hitscan Shooter.
Sync directly into an empty Roblox Studio Baseplate and press **Play** — the greybox arena, target dummies, spawns, world leaderboard, and HUD are all generated programmatically.

## Repository Structure

```text
default.project.json
src/
  shared/
    CountryData.luau
    WeaponConfig.luau
    RemoteSetup.luau
  server/
    Main.server.luau
    CountryService.luau
    LeaderboardService.luau
    CombatService.luau
    RoundService.luau
    GreyboxMapBuilder.luau
  client/
    Main.client.luau
    CombatClient.luau
    MobileControls.luau
    HudClient.luau
```

## PC Setup Checklist

1. **Install Rojo (CLI + Studio Plugin)**
   - Install the Rojo 7+ CLI (via Aftman, Foreman, Rokit, or the official GitHub release binary).
   - Install the matching **Rojo** plugin inside Roblox Studio.

2. **Start Rojo Sync**
   - From this repository root, run:
     ```bash
     rojo serve
     ```
   - Open an empty **Baseplate** place in Roblox Studio.
   - Open the Rojo plugin and click **Connect** (default `localhost:34872`).
   - Confirm the synced folders appear under `ReplicatedStorage.Shared`, `ServerScriptService.Server`, and `StarterPlayer.StarterPlayerScripts.Client`.

3. **Enable Studio API Services (for DataStores)**
   - Publish the place privately (File -> Publish to Roblox).
   - Open **Game Settings -> Security** and turn on **Enable Studio Access to API Services**.
   - Without API Services enabled, profiles and the weekly `OrderedDataStore` gracefully fall back to in-session state with console warnings.

4. **Swap Flag Asset IDs (Optional)**
   - Open `src/shared/CountryData.luau`.
   - Each country entry has a single-line config table with `FlagAssetId = ""`.
   - Replace `""` with your uploaded Decal/Image ID (e.g. `"rbxassetid://1234567890"`).
   - While `FlagAssetId` is empty, the UI cleanly renders text fallback badges such as `[GH]`.

5. **Test PC + Mobile**
   - **PC Solo Test:** Press **Play**. Confirm the one-time country modal appears, pick/confirm a country, and shoot the 3 stationary target dummies. You should see the banner `"Waiting for rival countries — dummy hits don't count"` and hitmarkers/resets after 3 seconds.
   - **PC Multi-Player Test:** Use **Test -> Start** with 2+ local players to verify friendly fire rules, killfeed, LOS-safe spawning, `Occluded` highlight outlines, and `AlwaysOnTop = false` overhead badges.
   - **Mobile Test:** Switch to the **Device** emulator (e.g. iPhone) in Studio to verify touch detection, default **Auto-Fire ON** toggle, soft aim assist sensitivity dampening, auto-reload, and thumb-friendly Reload/Weapon/Auto buttons.

6. **Publish**
   - Stop any running playtest.
   - Set Max Players / Server Size under **Game Settings -> Places** (recommended: 16–24).
   - Save and **Publish to Roblox**.
   - Private servers automatically skip global `OrderedDataStore` writes so private testing does not affect public weekly standings.
