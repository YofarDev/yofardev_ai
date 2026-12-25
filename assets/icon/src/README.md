# App icon

The avatar in a speech bubble. `bust.webp` (avatar) and `mark.png` (hair and
glasses, for Android themed icons) are the masters; `make_icon.py` draws the
rest. To rebuild every platform:

```bash
./assets/icon/src/build.sh
```

The Android background colour is also in
`android/app/src/main/res/values/ic_launcher_background.xml`.
