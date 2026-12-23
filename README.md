# bulkcrop

A small native macOS app that crops a batch of screenshots with one box. Made for call screenshots,
where you want to keep the shared content and drop the meeting window around it.

![bulkcrop with three screenshots loaded](docs/screenshot.png)

1. Drop screenshots, or a folder of them, on the window or the Dock icon.
2. Draw a box around the content. It applies to every image, and each thumbnail shows it.
3. Press **Crop** (Cmd+S) to save copies in a `Cropped` folder next to the originals.
   Or press **Crop & Replace** (Cmd+Shift+S) to swap the originals for their crops. It asks first,
   and the originals go to the Trash.

- The box is remembered for each image size, so the next batch of the same size is ready to crop.
- Images of another size start with the same box, scaled to fit. Adjust it once for that size.
- **Different box for this image** handles a one-off. Its thumbnail outline turns orange.
- **Copy This One** (Cmd+Shift+C) puts the cropped image on the clipboard.

Everything runs on your Mac. The app makes no network calls.

## Install

Requires macOS 14 or later and the Swift 6 Command Line Tools (`xcode-select --install`). Full Xcode is not needed.

```bash
git clone https://github.com/alphatango-sonar/bulkcrop.git
cd bulkcrop
scripts/build.sh --install
```

This puts `bulkcrop.app` in `/Applications`, or in `~/Applications` if you do not have admin rights.

## Development

```bash
scripts/build.sh         # build/bulkcrop.app
swift run CropSelfTest   # checks for the crop maths, export and replace
```

## License

[MIT](LICENSE)
