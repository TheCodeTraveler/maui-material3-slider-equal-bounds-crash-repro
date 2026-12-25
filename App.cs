using System.ComponentModel;
using System.Globalization;
using System.Runtime.CompilerServices;

namespace Repro;

public static class MauiProgram
{
	public static MauiApp CreateMauiApp() => MauiApp.CreateBuilder().UseMauiApp<App>().Build();
}

public class App : Application
{
	// CI picks the case; a plain run shows the bug
	public static string Case { get; set; } = "loading-duration";

	protected override Window CreateWindow(IActivationState? activationState) => new(CreatePage());

	static ContentPage CreatePage()
	{
		var slider = CreateSlider(Case);
		slider.HandlerChanged += (_, _) => ReproLog.Write($"case={Case} nativeView={slider.Handler?.PlatformView?.GetType().FullName}");

		var page = new ContentPage { Content = new VerticalStackLayout { Padding = 40, Spacing = 20, Children = { new Label { Text = Case }, slider } } };
		page.Loaded += async (_, _) =>
		{
			ReproLog.Write(string.Create(CultureInfo.InvariantCulture, $"case={Case} LOADED minimum={slider.Minimum} maximum={slider.Maximum}"));
			await Task.Delay(TimeSpan.FromSeconds(5));
			ReproLog.Write(string.Create(CultureInfo.InvariantCulture, $"case={Case} ALIVE after 5 s, value={slider.Value}"));
		};

		return page;
	}

	static Slider CreateSlider(string reproCase) => reproCase switch
	{
		// A media player: the duration is 0 until the media is loaded
		"loading-duration" => CreatePlayerSlider(new PlayerViewModel()),
		"loaded-duration" => CreatePlayerSlider(new PlayerViewModel { Duration = 240 }),
		"equal-bounds" => new Slider { Minimum = 0, Maximum = 0 },
		"minimum-above-maximum" => new Slider { Minimum = 10 },
		"valid-bounds" => new Slider { Minimum = 0, Maximum = 100 },
		_ => throw new ArgumentException($"Unknown case: {reproCase}")
	};

	static Slider CreatePlayerSlider(PlayerViewModel player)
	{
		var slider = new Slider { BindingContext = player };
		slider.SetBinding(Slider.MaximumProperty, static (PlayerViewModel viewModel) => viewModel.Duration);
		slider.SetBinding(Slider.ValueProperty, static (PlayerViewModel viewModel) => viewModel.Position, BindingMode.TwoWay);

		return slider;
	}
}

public class PlayerViewModel : INotifyPropertyChanged
{
	public event PropertyChangedEventHandler? PropertyChanged;

	public double Duration
	{
		get;
		set
		{
			field = value;
			OnPropertyChanged();
		}
	}

	public double Position
	{
		get;
		set
		{
			field = value;
			OnPropertyChanged();
		}
	}

	void OnPropertyChanged([CallerMemberName] string propertyName = "") => PropertyChanged?.Invoke(this, new(propertyName));
}

public static class ReproLog
{
	public static void Write(string message) => Android.Util.Log.Info("SLIDERREPRO", $"SLIDERREPRO {message}");
}
