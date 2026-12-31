# ForeverGo Fishing

This addon does not run yet. It was part of ForeverGo up to Beta 6 (folder `ForeverGo_Fishing`) and gets rebuilt on `ForeverGoAPI`. Nothing packs it into the app.

- `*.lua` and `ForeverGoFishing.toc` are unchanged from commit `df8b5945`, the last one where Fishing worked inside ForeverGo. They still use ForeverGo's own functions, and some of those are gone.
- `spec/` has its three specs. They need ForeverGo and `grid_world.lua` as in `df8b5945`. `fishing_spec.lua` also tested Portrait mode; that part lives on in `app/src/test/lua/portrait_spec.lua`.
- `texts/` has the texts the app showed for it, in all 15 languages. The texts in the game are in `Row.lua`.
- The app's side (the switch, its page with the warning, the second key) is in `df8b5945` too.

The folder is not called `ForeverGo_Fishing`, because ForeverGo Beta 6 writes its own files into a folder of that name at every start.

ForeverGo's saved data may still hold a player's weapons, hat, gloves and boots from before the pole (`fishGear` in `ForeverGoCharDB`). ForeverGo leaves it alone, so the new addon can offer them once.

## Two known faults of the fishing row

Both were seen on the phone with Dev 269 (2026-12-31, landscape) and are still in this code. The causes come from reading `Row.lua` only.

1. The row's first place is where the Loot window opens, and it covers the character. Likely cause: the search for a free place (`EditMode.Free`) does not know the Loot window.
2. After a reload with a saved place, Reset position in Edit Mode puts the row on the cast bar. After Save and Exit it is at its first place again, so Edit Mode shows another place than the player gets. Likely cause: with a saved place the search is skipped, and Reset uses the plain `default` (bottom centre).
