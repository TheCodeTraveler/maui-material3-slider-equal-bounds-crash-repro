using Microsoft.Maui.Handlers;

namespace Repro;

// The fix suggested in the issue, applied from app code
public static class SliderRangeFix
{
	public static void Apply()
	{
		SliderHandler2.Mapper.AppendToMapping(nameof(ISlider.Minimum), UpdateRange);
		SliderHandler2.Mapper.AppendToMapping(nameof(ISlider.Maximum), UpdateRange);
		SliderHandler2.Mapper.AppendToMapping(nameof(ISlider.Value), UpdateRange);
	}

	static void UpdateRange(SliderHandler2 handler, ISlider slider)
	{
		var minimum = (float)slider.Minimum;
		// Google's slider throws unless valueFrom is smaller than valueTo
		var maximum = MathF.Max((float)slider.Maximum, MathF.BitIncrement(minimum));

		handler.PlatformView.ValueFrom = minimum;
		handler.PlatformView.ValueTo = maximum;
		// It also throws for a value outside that range, and MAUI's Value is Maximum when Minimum is greater
		handler.PlatformView.Value = Math.Clamp((float)slider.Value, minimum, maximum);
	}
}
