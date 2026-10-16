import 'package:flutter/material.dart';

import '../splash_style.dart';

/// The name, spelled out one letter at a time.
///
/// Each letter fades and rises into place on its own phase of the splash's one
/// controller, so the word is *spelled* rather than cross-faded in — and the
/// letters arrive a fraction of their own height apart, which is what makes it
/// read as writing instead of as a wipe.
///
/// The letters are separate widgets rather than one `Text` because Flutter has no
/// per-glyph animation, and one `Text` per letter is the only way to move them
/// independently. What that costs is the kerning of a single run: at this size in
/// a weight this heavy the pairs in "LyaiDeu" (`Ly`, `ai`, `De`) are far enough
/// apart not to need it, and [SplashStyle.wordmarkGap] stands in for the tracking
/// the single `Text` would have applied.
///
/// Deliberately no sheen, no shadow, no shader of any kind. There used to be a
/// `ShaderMask` travelling a band of white across the word, and it was the most
/// expensive thing on this screen: a saveLayer rebuilt over text every frame,
/// during the exact second a WebView is starting up underneath it. Seven cheap
/// opacity-and-offset letters are everything an 800 ms splash needs.
class SplashWordmark extends StatelessWidget {
  const SplashWordmark({required this.letters, super.key});

  /// One animation per letter, 0 while it is arriving and 1 once it has settled.
  ///
  /// All of them share the splash's single controller, so they cannot fall out
  /// of step with the exit fade.
  final List<Animation<double>> letters;

  @override
  Widget build(BuildContext context) {
    // Grapheme clusters, not `split('')`. `SplashStyle.wordmarkText` is ASCII
    // today so the two agree, but a name is not something to rebrand into
    // mojibake: `characters` comes in with `flutter/widgets.dart`, so it costs
    // nothing, and `SplashStyle.letterPhase` is driven off this same list, so the
    // letter count and the phases can never disagree.
    final graphemes = SplashStyle.wordmarkText.characters.toList();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < graphemes.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: SplashStyle.wordmarkGap),
          _Letter(text: graphemes[i], entrance: letters[i]),
        ],
      ],
    );
  }
}

/// One letter of the wordmark, arriving on its own phase.
class _Letter extends StatelessWidget {
  const _Letter({required this.text, required this.entrance});

  /// One grapheme cluster of [SplashStyle.wordmarkText].
  final String text;

  /// When this letter arrives, 0 to 1.
  final Animation<double> entrance;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: entrance,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, SplashStyle.letterRise),
          end: Offset.zero,
        ).animate(entrance),
        child: Text(
          text,
          style: const TextStyle(
            color: SplashStyle.wordmark,
            fontSize: SplashStyle.wordmarkSize,
            fontFamily: SplashStyle.wordmarkFamily,
            fontWeight: SplashStyle.wordmarkWeight,
            // Explicitly none, and load-bearing that it is explicit: a `Text`
            // inherits whatever it does not set, and the splash overlay sits
            // outside any `Material`, so what it inherits its decoration from
            // is `MaterialApp`'s fallback style — red monospace with a yellow
            // double underline (`debugLabel: 'fallback style; consider putting
            // your text in a Material'`). That underline shipped on every
            // device until this line existed. There is no `letterSpacing` here
            // either: a single glyph has no run to space, which is why the
            // gaps between letters are explicit `SizedBox`es in
            // [SplashWordmark.build].
            decoration: TextDecoration.none,
            // Tighter than the font's own default, so the cap height of the name
            // sits close under the road instead of floating away from it, and so
            // every letter's box is the same height — which is what keeps the
            // `SlideTransition` rise measured against a consistent box.
            height: 1.1,
          ),
        ),
      ),
    );
  }
}
