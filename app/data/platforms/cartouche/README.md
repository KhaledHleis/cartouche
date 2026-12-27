Platform and emulator ("player") definitions written for Cartouche, in the Daijishō format of
`../daijishou/`: for platforms Daijishō has no definition of, for the Switch, whose Daijishō definition lists
emulators no longer maintained and takes a game's content files (`.nca`, `.nso`) for games, and for the Mega Drive,
which Cartouche names by its PAL name where Daijishō uses the American one (Genesis). They are read together with
`../daijishou/`; a file named like one of it replaces it (`SegaGenesis.json`) and keeps its platform id and players,
so libraries and stored choices stay valid. Any other file name or platform id must not repeat one of it.

The PlayStation Vita has no player yet: its emulators (Vita3K, EmuCoreV) start a game by the title ID written inside
its `.psvita` file, which a launch template cannot read. Its players come with the console's launch; until then no file
of it is a game.

A Switch game's updates and DLC are files of the same formats as the game. The platform's `acceptedFilenameRegex` leaves
them out by their names: a title id in brackets that does not end in `000` (`800` for an update, another number for a
DLC), or a `[UPD]`, `(Update)` or `[DLC]` tag. A name that also holds the game's own title id is the game. The players
come from Daijishō's own Switch definition, the emulators still maintained only; Eden Nightly alone opens the
compressed `.nsz` and `.xcz` there.
