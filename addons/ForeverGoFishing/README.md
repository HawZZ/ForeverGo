# ForeverGo Fishing

An addon for ForeverGo: while a fishing pole is on, the main button casts and reels in, and a few small buttons are there for the lure, food and changing gear. It was part of ForeverGo up to Beta 6 (folder `ForeverGo_Fishing`, last in commit `df8b5945`). Now it is its own addon with its own version, and the app brings it along, off until the player turns it on.

It uses only `ForeverGoAPI` and the game's own functions. The one exception is `fishGear` in `ForeverGoCharDB`: the weapons, hat, gloves and boots an older ForeverGo saved from before the pole. It reads them, offers them once and never writes there.

When Portrait mode goes on and a pole is in the bags, a small window asks "Do you want to fish?". Yes puts on the pole and the fishing hat, boots and gloves, and with the pole come the buttons, the vibration on a bite and the clearer splash. When Portrait mode goes off with the pole on, it asks once about the way back: weapons, clothes and volumes. "Not now" and "Keep pole" last until the phone is turned the next time. "Fishing pole" in ForeverGo's menu does the same both ways without turning.

While a lure is in the bags and none on the pole, the main button puts it on with one tap and casts with the next. That, the vibration and the sound each have a switch in the addon's window, on at first.

Without the app's Interact key (`AddonKey.ON`, off in Beta 6.1) nothing asks about Interact, and the addon's own buttons only cast. ForeverGo's main button is the player's own while the line is out, so it can be Use on the bobber.

One tap is one action. Nothing casts, reels in, equips or uses an item without the player's tap on a secure button.

The folder is not called `ForeverGo_Fishing`, because ForeverGo Beta 6 writes its own files into a folder of that name at every start. When that old addon is loaded, this one only says so in the chat.

## Specs

From the repo root:

    for s in start row place ask; do lua addons/ForeverGoFishing/spec/${s}_spec.lua; done

`start_spec` has the start and what must never run, `row_spec` the buttons, gear, sound and bite, `place_spec` the places on both screens, `ask_spec` the question. `spec/world.lua` loads the addon into ForeverGo's own test client with the real `ForeverGoAPI`.

## Where it is

The game's files are in `app/src/main/assets/wow/addons/ForeverGoFishing`, because the app brings the addon along (`FishingAddon.kt`): installed at every start, and load on demand, so never loaded, until the player turns on Fishing in Settings, Controls, Extra modes. The addon knows nothing of that. To publish it by itself, zip that folder:

    cd app/src/main/assets/wow/addons && zip -rX ForeverGoFishing.zip ForeverGoFishing
