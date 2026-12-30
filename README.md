# Nightreign Daybreak + Seamless Co-op installer

A small Windows installer that sets up the [Daybreak](https://www.nexusmods.com/eldenringnightreign/mods/578) mod for Elden Ring Nightreign so a group of up to 6 can play it through [Seamless Co-op](https://www.nexusmods.com/eldenringnightreign/mods/3).

### [Download the installer](https://github.com/rdmulford/nightreign-daybreak-seamless-coop-installer/releases/latest/download/Daybreak-Coop-Installer.zip)

![The installer window. Four mods say Ready, and two show an Open page button.](docs/images/installer.png)

## Before you start

- Elden Ring Nightreign on Steam, fully updated (version 1.03.3)
- The Forsaken Hollows DLC
- A free [Nexus Mods](https://www.nexusmods.com) account
- About 15 GB of free space

## Install

1. [Download the installer](https://github.com/rdmulford/nightreign-daybreak-seamless-coop-installer/releases/latest/download/Daybreak-Coop-Installer.zip).
2. Right-click the zip, choose **Extract All**, and open the new folder.
3. Double-click **Install Daybreak Co-op**. If Windows says it protected your PC, click **More info**, then **Run anyway**.
4. Mods you already have say **Ready**. For each of the others, click **Open page**, sign in to Nexus, and download the file named in the window. Leave the files in Downloads. The window updates by itself.
5. When every mod says **Ready**, click **Install**.

**Already have the mods somewhere else?** Click **My mods are in another folder...** and choose the folder. Zipped and unzipped mods both work.

## Play

1. Open **Nightreign Daybreak Co-op** from your desktop.
2. Create a party and invite your friends through Steam, as usual.

Everyone must install with the same version of this installer. Don't update the mods one at a time, or you may not be able to join each other.

## Your normal game and saves

The mods go in their own folder, not in the game folder. Your normal Nightreign, any other Seamless Co-op setup, and their saves stay as they are. Daybreak uses its own save, and the installer backs up your saves first.

## Known problems

- Daybreak's team doesn't support Seamless Co-op, and says it tends to break some night bosses, especially with 4 to 6 players. **Please don't report co-op bugs to them.**
- Some raids and bosses may misbehave for players 4 to 6. The gameplay part of 6 Player Fixes conflicts with Daybreak, so only its helper file is used.

## If something goes wrong

| Problem | What to do |
|---|---|
| A mod says **Wrong version** | Click **Open page** and download the exact file named in the window. |
| A file disappeared during the install | Your antivirus probably removed it. Allow the file in its history, then install again. |
| Nightreign has been updated since the installer was made | Check this page for a newer installer. |
| You can't join a friend | Check that you both used the same installer version. |

## Uninstall

Open the install folder (normally `Games\Nightreign Daybreak Co-op` on the same drive as the game) and run **Uninstall Daybreak Co-op**. Your saves are kept.

## What it installs

| Mod | Version |
|---|---|
| [Daybreak](https://www.nexusmods.com/eldenringnightreign/mods/578) | 2.1.9 Hotfix 1 |
| [Seamless Co-op](https://www.nexusmods.com/eldenringnightreign/mods/3) | 1.1.3 |
| [6 Player Fixes](https://www.nexusmods.com/eldenringnightreign/mods/596) (`LilyHook.dll` only) | 1.1.1 |
| [RevenantFix](https://www.nexusmods.com/eldenringnightreign/mods/864) | 1.0.1 |
| [SixUI](https://www.nexusmods.com/eldenringnightreign/mods/1057) and its Daybreak patch | 1.1.0 |
| [Mod Engine 3](https://github.com/garyttierney/me3) (included in the zip) | 0.14.0 |

The Nexus mods aren't included here, because their authors don't allow re-uploading. You download them from the authors' own pages. All credit goes to them. This project isn't affiliated with any of the mod authors or FromSoftware.

## For whoever maintains this

- `installer/` is what goes in the zip. `python tools/package.py` builds it into `dist/`.
- To move to new mod versions, download the new files, update the names and versions in `tools/make_manifest.py`, then run `python tools/make_manifest.py <downloads folder> installer`.
- Run the tests in Windows PowerShell with `Invoke-Pester tests`. Run `package.py` once first, because it downloads Mod Engine 3.
