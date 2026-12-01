# ClackBar — Mechanical Switch Sounds for macOS

**ClackBar** is a lightweight, native macOS menu bar & Switch Studio app (Swift + CoreAudio `AVAudioEngine`) that plays real 48 kHz studio recordings of iconic mechanical switches whenever you type across any macOS app.

## Download & Install (macOS 14+ · Apple Silicon & Intel)

- **Live Switch Demo & Download Website:** [https://loganuy-cmd.github.io/clackbar/](https://loganuy-cmd.github.io/clackbar/)
- **Direct `.dmg` Installer:** [Download `ClackBar.dmg` (Latest Release)](https://github.com/loganuy-cmd/clackbar/releases/latest/download/ClackBar.dmg)

### One-Line Terminal Install (Skips Gatekeeper Prompt Automatically)

```bash
curl -fsSL https://loganuy-cmd.github.io/clackbar/install.sh | bash
```

*(If installing manually via `ClackBar.dmg`, drag **ClackBar** to **Applications**. On first launch, if macOS displays an unverified-developer prompt, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.)*

### Enable System-Wide Typing

1. Launch **ClackBar** and click the orange **`Enable System-Wide…`** button at the top.
2. In **System Settings → Accessibility**, toggle **`ClackBar`** **ON**.
3. The badge turns green (**`SYSTEM-WIDE`**)—close the window anytime and ClackBar stays in your top-right menu bar (`⌘⇧M` mutes/unmutes globally).

---

## 15 Included Switch Sound Packs

- **Tactile:** Drop Holy Panda, Cherry MX Brown (PBT), Everglide Oreo
- **Linear:** NovelKeys Cream, Gateron Ink Black, Gateron Ink Red, Durock Alpaca, Turquoise Tealios, Cherry MX Red (PBT), Cherry MX Black (PBT)
- **Clicky & Capacitive:** Cherry MX Blue (PBT), Kailh Box Navy, Alps SKCM Blue, IBM Buckling Spring, Topre Capacitive

---

## Building from Source

```bash
# Build local ClackBar.app
./scripts/build_app.sh

# Build Universal (arm64 + x86_64) ClackBar.dmg and ClackBar-macOS.zip in dist/
./scripts/package_dmg.sh 1.0.0
```

## License & Audio Credits

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for MIT notices covering switch recordings by Thomas Lai (`tplai/kbsim`) and Hai Nguyen (`hainguyents13/mechvibes`).
