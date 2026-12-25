# Card artwork — origin and licence status

These 42 images were copied on 2026-12-25, at Hosein's instruction, from the
cloned fan-made source repo (`../../source/public/assets/cards/`,
DomiIRL/exploding-kittens @ `0af5be3`) into the same layout:
`{attack,skip,shuffle,favor,nope,see_the_future,cat_card,defuse,
exploding_kitten}/{variant}.png` plus `back/0.jpg`.

Honest licence status (see `../../REPORT_FA.md` section 8): the images are
scans/photos of the official printed Exploding Kittens cards (the printed
"ORIGINAL EDITION" / "PARTY PACK" marks are visible on them). The source
repo's MIT licence covers its code; it does not necessarily cover this
artwork, because the repo author is not the artwork's owner. This build is
Hosein's private, offline build; do not redistribute these images (or a
build containing them) publicly without replacing the artwork first.
`scripts/ui/card_view.gd` keeps a coloured procedural fallback face, so
swapping in original art later only means replacing this folder.

Notes: `skip/3.png` in the source is actually a JPEG with a .png name; it
was converted to a real PNG here (same image, 408x584) so Godot imports it.
`favor/0.png` == `favor/2.png` and `favor/1.png` == `favor/3.png` byte for
byte in the source (only 2 unique Favor images). `nope/4.png` exists but
the deck uses Nope variants 0-3 only. All 5 cat variants are present and
used (0 beard, 1 cattermelon, 2 hairy potato, 3 rainbow, 4 tacocat).
Originals total ~29 MB; the .import settings cap textures at 512 px with
lossy compression + mipmaps, so imported textures total ~2.7 MB.
