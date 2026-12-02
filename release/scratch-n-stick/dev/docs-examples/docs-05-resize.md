# Shrink screenshots for the web

```zsh
mkdir -p resized && sips -Z 1600 *.png --out resized/
```

Every PNG in the folder, at most 1600 px on its longest side, saved into `resized/`.
