# ForeverGo Fishing

An addon for ForeverGo: while a fishing pole is on, the main button casts and reels in, and a few small buttons are there for the lure, food and changing gear. It was part of ForeverGo up to Beta 6 (folder `ForeverGo_Fishing`, last in commit `df8b5945`). Now it is its own addon and nothing packs it into the app.

It uses only `ForeverGoAPI` and the game's own functions. The one exception is `fishGear` in `ForeverGoCharDB`: the weapons, hat, gloves and boots an older ForeverGo saved from before the pole. It reads them, offers them once and never writes there.

One tap is one action. Nothing casts, reels in, equips or uses an item without the player's tap on a secure button.

The folder is not called `ForeverGo_Fishing`, because ForeverGo Beta 6 writes its own files into a folder of that name at every start. When that old addon is loaded, this one only says so in the chat.

## Specs

From the repo root:

    for s in start row place; do lua addons/ForeverGoFishing/spec/${s}_spec.lua; done

`start_spec` has the warning, the start and what must never run, `row_spec` the buttons, gear, sound and bite, `place_spec` the places on both screens. `spec/world.lua` loads the addon into ForeverGo's own test client with the real `ForeverGoAPI`.

## Zip

The zip has one folder, `ForeverGoFishing`, without the specs, the app texts and this file:

    cd addons && zip -rX ForeverGoFishing.zip ForeverGoFishing -i '*.lua' '*.toc' -x '*/spec/*'

`texts/` has the texts the app showed for Fishing, in 15 languages. The game's texts are in `Texts.lua`.

## Known limit

With ForeverGo's button grid on a phone screen of 2340 x 1080, the first place of the row reaches into the edge of the character's zone. ForeverGo's search for a free place also keeps off the hidden Spellwheel, so it finds none for five buttons, and it does not tell the addon. The player can move the row in Edit Mode.
