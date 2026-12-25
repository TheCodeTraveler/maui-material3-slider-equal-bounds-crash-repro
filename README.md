# .NET MAUI: a Material 3 Slider with Maximum equal to Minimum crashes the app on Android

```csharp
// UseMaterial3 is on, and the duration is 0 until the media is loaded
slider.SetBinding(Slider.MaximumProperty, static (PlayerViewModel viewModel) => viewModel.Duration);
```

The app crashes while the page is laid out:

```
java.lang.IllegalStateException: valueFrom(0.0) must be smaller than valueTo(0.0)
    at com.google.android.material.slider.BaseSlider.validateValues
```

The same happens when `Minimum` is greater than `Maximum`. Without `UseMaterial3`, the slider accepts all of these values.

Issue: https://github.com/dotnet/maui/issues/42439

## Run it

With an Android emulator running:

```sh
dotnet build -t:Run -f net11.0-android
```

For the control, delete `bin` and `obj` first (an incremental build keeps the old slider), then:

```sh
dotnet build -t:Run -f net11.0-android -p:UseMaterial3=false
```

## Expected and actual

Expected: no crash. The slider shows an empty or full track.

Actual:

| Case | Slider | `UseMaterial3` | Without it | With the suggested fix |
| --- | --- | --- | --- | --- |
| `loading-duration` | `Maximum` bound to a duration that is still 0 | **Crashes** | Runs | Runs |
| `equal-bounds` | `Minimum = 0, Maximum = 0` | **Crashes** | Runs | Runs |
| `minimum-above-maximum` | `Minimum = 10` (default `Maximum` is 1) | **Crashes** | Runs | Runs |
| `loaded-duration` | `Maximum` bound to a duration of 240 | Runs | Runs | Runs |
| `valid-bounds` | `Minimum = 0, Maximum = 100` | Runs | Runs | Runs |

A plain run shows `loading-duration`. Pick another case, with or without the fix:

```sh
adb shell am start -S -n com.example.material3sliderrepro/.MainActivity -e case equal-bounds --ez fix true
```

The fix is in [SliderRangeFix.cs](Platforms/Android/SliderRangeFix.cs). It uses `SliderHandler2.Mapper`, so an app can use it as a workaround.

The workflow runs every case as `bug` (`UseMaterial3`), `control` (without it) and `fix`. It is green only when every result matches the table.

## Versions

- .NET SDK 11.0.100, workload set 11.0.100.1
- Microsoft.Maui.Controls 11.0.20
- Xamarin.Google.Android.Material 1.14.0.5
- Android API 36 emulator
