/// One screen of the first-launch onboarding.
///
/// Plain data: the page reads it and nothing else does, so adding or reordering
/// a slide is an edit to [onboardingSlides] and to nothing else.
class OnboardingSlide {
  const OnboardingSlide({
    required this.heading,
    required this.body,
    required this.asset,
    required this.imageLabel,
    required this.actionLabel,
  });

  /// The one line of large type. Short enough to stay one or two lines even at
  /// a large system font size.
  final String heading;

  /// The paragraph under it.
  final String body;

  /// The illustration, as a path in the asset bundle.
  ///
  /// A string rather than an `AssetImage` so that a missing file is something
  /// the illustration widget can report and draw a placeholder for, instead of
  /// a hard error at startup.
  final String asset;

  /// What the illustration shows, for a screen reader.
  ///
  /// The artwork is decoration to a sighted user and content to everyone else:
  /// it is the first thing anyone learns about what this app delivers, and it
  /// carries none of the slide's words.
  final String imageLabel;

  /// The caption on the primary button.
  final String actionLabel;
}

/// The three screens, in the order they are shown.
///
/// Deliberately claims nothing the service does not do: no delivery time is
/// promised, no safety is promised, and the area is left for the website to
/// state. The last slide's body says what actually happens — you order, you can
/// follow it, it arrives.
const List<OnboardingSlide> onboardingSlides = <OnboardingSlide>[
  OnboardingSlide(
    heading: 'Your City, Delivered.',
    body:
        'Your favorite meals, drinks, groceries, and everyday essentials — '
        'delivered right to your doorstep.',
    asset: 'assets/images/onboarding/onboarding_delivery.webp',
    imageLabel:
        'A LyaiDeu rider on a scooter, with an insulated delivery bag on his '
        'back.',
    actionLabel: 'Next →',
  ),
  OnboardingSlide(
    heading: 'Everything You Need, One App.',
    body:
        'From delicious bites and refreshing drinks to groceries and daily '
        'essentials, find what you need in one place.',
    asset: 'assets/images/onboarding/onboarding_variety.webp',
    imageLabel:
        'Food, drinks, groceries and everyday essentials around a phone '
        'showing the LyaiDeu app.',
    actionLabel: 'Next →',
  ),
  OnboardingSlide(
    heading: 'Order Easy. Track Every Step.',
    body:
        'Place your order, follow its progress, and get your essentials '
        'delivered with ease.',
    asset: 'assets/images/onboarding/onboarding_tracking.webp',
    imageLabel:
        'A LyaiDeu rider handing a bag of groceries to a customer at her door, '
        'beside a phone showing the delivery route.',
    actionLabel: 'Get Started',
  ),
];
