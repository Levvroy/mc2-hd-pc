# Notice

## The game

*Modern Combat 2: Black Pegasus HD* and its code, art, music, text, and name belong to Gameloft. This project is unofficial and has no connection to Gameloft.

- The repository contains no IPA, executable, assets, saves, or symbol lists from the game, and no instructions for getting or decrypting it.
- The images in `docs/images/`, including the banner and GIF, are recordings of the running game and show its art. They document the project and are not covered by its licenses.
- `patches/0004-add-pc-mode.patch` contains memory addresses, single machine code instructions that are compared before they are replaced, and new hint texts with their positions. The original texts are not included.
- Do not share your copy of the game or any file extracted with `tools/`.
- Nothing here unlocks paid content or bypasses a licence check.

Rights holders can open an issue to ask for changes or removal.

## Licenses

| Files | License |
|---|---|
| `patches/*.patch`, and touchHLE's source after applying them | [MPL-2.0](LICENSE-MPL-2.0) |
| Everything else, except the images | [MIT](LICENSE) |

The patches are for [touchHLE v0.3.0](https://github.com/touchHLE/touchHLE/tree/v0.3.0) (commit `8eb3418`). Its complete source is available there, and `build.sh` downloads it. According to touchHLE's README, *binaries* of it are under the GNU GPL version 3 or later because of its dependencies. This repository doesn't distribute any.

## Other software

`build.sh` installs these on your computer. None of them are in this repository.

| Component | License |
|---|---|
| touchHLE and its dependencies | run touchHLE with `--copyright` for the list |
| Rust toolchain | MIT or Apache-2.0 |
| Ubuntu packages | see `/usr/share/doc/<package>/copyright` |

The tools use [Capstone](https://www.capstone-engine.org) (BSD), [Pillow](https://python-pillow.org) (MIT-CMU), and [python-xlib](https://github.com/python-xlib/python-xlib) (LGPL-2.1), which you install with pip.
