# Characters (v1.31 Phase 3)

Approved character artwork, integrated unchanged. Only the sizes the
UI needs are shipped here (the full packages live outside the game in
`art-prototype/fuse-final-package/` and `art-prototype/sister-cats-final/`):

| Index | Character | avatar_128 | avatar_256 | portrait_600x800 |
|-------|-----------|------------|------------|------------------|
| 0 | Fuse (فیوز) | seats/slots | profile | picker, winner |
| 1 | Luna (لونا) | seats/slots | profile | picker, winner |
| 2 | Miso (میسو) | seats/slots | profile | picker, winner |
| 3 | Bramble (برامبل) | seats/slots | profile | picker, winner |
| 4 | Zora (زورا) | seats/slots | profile | picker, winner |

All PNGs are transparent. Identity mapping/migration lives in
`scripts/ui/characters.gd` (`EKCharacters`): default seats are
0..4 = Fuse/Luna/Miso/Bramble/Zora, and pre-v1.31 ten-avatar values
fold modulo 5. Note: these PNGs are binaries, so the GitHub snapshot
push (UTF-8 text only) does not carry them; they ship in the APK.
