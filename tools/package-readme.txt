SkiPanel for Ski-E-O! Ski Resort Tycoon
=======================================

An in-game panel of extra controls: weather, snowmaking, trails, money,
guests, staff, marketing and more. Press F9 in a loaded resort, or click
the small "SkiPanel" tab at the right edge of the screen.

Open "SkiPanel guide.html" (in this folder) in your browser to see what
every button does.

This package contains two things:
  - SkiPanel, the mod itself
  - UE4SS, the free open-source mod loader it needs (MIT licence,
    https://github.com/UE4SS-RE/RE-UE4SS). Its licence is in
    SkiResortSimulator\Binaries\Win64\ue4ss\LICENSE.


INSTALL ON WINDOWS
------------------
1. Close the game.
2. In Steam, right-click "Ski-E-O! Ski Resort Tycoon" in your Library,
   then choose Manage > Browse local files. A folder opens. It contains
   folders named "Engine" and "SkiResortSimulator".
   (Usually: C:\Program Files (x86)\Steam\steamapps\common\skieogame)
3. From this package, copy the folder named "SkiResortSimulator" into
   that folder. Windows asks whether to merge with the folder that is
   already there: say yes. Nothing of the game is replaced; files are
   only added.
4. Start the game from Steam and load a resort. Press F9.

To check the files landed in the right place, this file must exist:
   ...\skieogame\SkiResortSimulator\Binaries\Win64\dwmapi.dll
and this folder:
   ...\skieogame\SkiResortSimulator\Binaries\Win64\ue4ss\Mods\SkiPanel


INSTALL ON A MAC
----------------
Please read this first: the mod loader (UE4SS) is a Windows program.
It cannot load into a game that runs as a native Mac app, so SkiPanel
does not work with a native macOS copy of the game.

It can only work on a Mac if you run the WINDOWS version of the game
through a Windows compatibility layer such as CrossOver or Whisky, with
the Windows version of Steam installed inside it. This has not been
tested, so treat it as an experiment.

If you play that way:
1. Close the game.
2. Open the "bottle" (the virtual Windows drive) that holds Windows
   Steam. In CrossOver: select the bottle, then "Open C: Drive".
   In Whisky: select the bottle, then "Open C: Drive".
3. Go to:
   Program Files (x86)/Steam/steamapps/common/skieogame
   It contains folders named "Engine" and "SkiResortSimulator".
4. Copy the "SkiResortSimulator" folder from this package into it.
   IMPORTANT: Finder REPLACES folders by default, which would delete the
   game. Hold the Option key while dragging and choose "Merge", or copy
   the two pieces by hand instead:
     - dwmapi.dll   -> SkiResortSimulator/Binaries/Win64/
     - the ue4ss folder -> SkiResortSimulator/Binaries/Win64/
5. In the bottle's settings (Wine Configuration > Libraries), add a
   library override for "dwmapi" set to "Native, then Builtin".
   Without it the mod loader is not started.
6. Start the game from Windows Steam inside the bottle, load a resort
   and press F9.

(A native Mac copy of the game lives in
~/Library/Application Support/Steam/steamapps/common/skieogame
but, as said above, SkiPanel cannot run there.)


USING IT
--------
- F9 opens and closes the panel. So does the "SkiPanel" tab on screen.
- Point at any button for a short explanation.
- Text too big or too small? Each tab ends with Smaller and Larger
  buttons. Your choice is remembered.
- The panel only opens once a resort is loaded, not at the main menu.


IF IT DOES NOT SHOW UP
----------------------
- Check the two paths under "Install on Windows" above.
- Make sure a resort is loaded, then press F9.
- After a game update the mod loader may need a newer version. Ask the
  person who sent you this.
- Look at ...\Binaries\Win64\ue4ss\UE4SS.log and send it along.


REMOVE IT
---------
Close the game, then delete from ...\SkiResortSimulator\Binaries\Win64:
  - the file dwmapi.dll
  - the folder ue4ss
The game is then exactly as it was. Saved resorts are not touched.


GOOD TO KNOW
------------
- This is an unofficial fan-made mod. Use it at your own risk and keep
  a spare save.
- Some buttons change your resort for good (adding lights or
  snowblowers, demolishing a trail). Their tooltips say so.
