import 'package:flutter/material.dart';

import '../loading_style.dart';
import 'skeleton_shimmer.dart';

/// What the user looks at while lyaideu.com loads for the first time.
///
/// Grey stand-ins for the mobile homepage's own regions, in the homepage's own
/// order: the header with its search bar, the hero banner with its heading and
/// buttons, the category chips, two product rails, and the bottom navigation.
/// Drawn on the site's own white, so the page arriving reads as the skeleton
/// filling in rather than as a new screen appearing.
///
/// Nothing here is text, an image, or a control — every block is a fixed-size
/// box, so there is nothing to localise, nothing to tap, and nothing a screen
/// reader announces. The whole thing is one static layout wrapped in one
/// [SkeletonShimmer]; the shimmer is the only thing that ever changes.
class PageSkeleton extends StatelessWidget {
  const PageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SkeletonShimmer(
      child: ColoredBox(
        color: LoadingStyle.background,
        child: Column(
          children: <Widget>[
            Expanded(
              // Never scrolls and never overflows: on a short screen the
              // second rail is simply cut off, exactly as a page would be
              // before it is scrolled.
              child: const SingleChildScrollView(
                physics: NeverScrollableScrollPhysics(),
                child: _Content(),
              ),
            ),
            const _BottomNav(),
          ],
        ),
      ),
    );
  }
}

/// Everything above the bottom navigation, in homepage order.
class _Content extends StatelessWidget {
  const _Content();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(height: 12),
          _Header(),
          SizedBox(height: LoadingStyle.headerGap),
          _Hero(),
          SizedBox(height: LoadingStyle.headerGap),
          _Chips(),
          SizedBox(height: LoadingStyle.sectionGap),
          _SectionHead(),
          SizedBox(height: LoadingStyle.tightGap),
          _Rail(),
          SizedBox(height: LoadingStyle.sectionGap),
          _SectionHead(),
          SizedBox(height: LoadingStyle.tightGap),
          _Rail(),
          SizedBox(height: LoadingStyle.sectionGap),
        ],
      ),
    );
  }
}

/// Logo, search bar and cart: the sticky header.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: <Widget>[
        SkeletonBlock(
          width: LoadingStyle.headerMark,
          height: LoadingStyle.headerMark,
        ),
        SizedBox(width: LoadingStyle.tightGap),
        Expanded(
          child: SkeletonBlock(
            width: double.infinity,
            height: LoadingStyle.searchHeight,
            radius: LoadingStyle.searchRadius,
          ),
        ),
        SizedBox(width: LoadingStyle.tightGap),
        SkeletonBlock(
          width: LoadingStyle.headerMark,
          height: LoadingStyle.headerMark,
          radius: LoadingStyle.pillRadius,
        ),
      ],
    );
  }
}

/// Banner, heading, copy and the two call-to-action buttons.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SkeletonBlock(
          width: double.infinity,
          height: LoadingStyle.heroHeight,
          radius: 16,
        ),
        const SizedBox(height: LoadingStyle.tightGap),
        const FractionallySizedBox(
          widthFactor: LoadingStyle.heroTitleWidth,
          alignment: Alignment.centerLeft,
          child: SkeletonBlock(
            width: double.infinity,
            height: LoadingStyle.heroTitleHeight,
          ),
        ),
        const SizedBox(height: LoadingStyle.textGap),
        const FractionallySizedBox(
          widthFactor: LoadingStyle.heroSubtitleWidth,
          alignment: Alignment.centerLeft,
          child: SkeletonBlock(
            width: double.infinity,
            height: LoadingStyle.heroSubtitleHeight,
          ),
        ),
        const SizedBox(height: LoadingStyle.tightGap),
        Row(
          children: const <Widget>[
            SkeletonBlock(
              width: LoadingStyle.heroButtonWidth,
              height: LoadingStyle.heroButtonHeight,
              radius: LoadingStyle.pillRadius,
            ),
            SizedBox(width: LoadingStyle.textGap),
            SkeletonBlock(
              width: LoadingStyle.heroButtonWidth,
              height: LoadingStyle.heroButtonHeight,
              radius: LoadingStyle.pillRadius,
            ),
          ],
        ),
      ],
    );
  }
}

/// The category chips under the hero.
class _Chips extends StatelessWidget {
  const _Chips();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (var i = 0; i < 4; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: LoadingStyle.chipGap),
          const SkeletonBlock(
            width: LoadingStyle.chipWidth,
            height: LoadingStyle.chipHeight,
            radius: LoadingStyle.pillRadius,
          ),
        ],
      ],
    );
  }
}

/// A rail heading: the section title and its "view all" link.
class _SectionHead extends StatelessWidget {
  const _SectionHead();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: <Widget>[
        Expanded(
          child: SkeletonBlock(
            width: double.infinity,
            height: LoadingStyle.sectionTitleHeight,
          ),
        ),
        SizedBox(width: LoadingStyle.tightGap),
        SkeletonBlock(
          width: LoadingStyle.sectionLinkWidth,
          height: LoadingStyle.sectionLinkHeight,
        ),
      ],
    );
  }
}

/// A horizontal rail of product cards.
///
/// A scroll view that never scrolls: the cards after the fold are clipped by
/// the viewport rather than overflowing, on any width, with no per-screen
/// arithmetic.
class _Rail extends StatelessWidget {
  const _Rail();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          for (var i = 0; i < 3; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: LoadingStyle.cardGap),
            const _ProductCard(),
          ],
        ],
      ),
    );
  }
}

/// Image, name, store, and the price-plus-add row.
class _ProductCard extends StatelessWidget {
  const _ProductCard();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: LoadingStyle.cardWidth,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SkeletonBlock(
            width: double.infinity,
            height: LoadingStyle.cardImageHeight,
          ),
          SizedBox(height: LoadingStyle.textGap),
          SkeletonBlock(
            width: double.infinity,
            height: LoadingStyle.cardNameHeight,
          ),
          SizedBox(height: LoadingStyle.textGap),
          FractionallySizedBox(
            widthFactor: LoadingStyle.cardStoreWidth,
            alignment: Alignment.centerLeft,
            child: SkeletonBlock(
              width: double.infinity,
              height: LoadingStyle.cardStoreHeight,
            ),
          ),
          SizedBox(height: LoadingStyle.textGap),
          Row(
            children: <Widget>[
              Expanded(
                child: FractionallySizedBox(
                  widthFactor: LoadingStyle.cardPriceWidth,
                  alignment: Alignment.centerLeft,
                  child: SkeletonBlock(
                    width: double.infinity,
                    height: LoadingStyle.cardPriceHeight,
                  ),
                ),
              ),
              SkeletonBlock(
                width: LoadingStyle.cardAddWidth,
                height: LoadingStyle.cardAddHeight,
                radius: LoadingStyle.pillRadius,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Home, categories, stores, cart and profile.
class _BottomNav extends StatelessWidget {
  const _BottomNav();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: LoadingStyle.bottomNavHeight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: <Widget>[
          for (var i = 0; i < 5; i++)
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SkeletonBlock(
                  width: LoadingStyle.navIconSize,
                  height: LoadingStyle.navIconSize,
                  radius: LoadingStyle.pillRadius,
                ),
                SizedBox(height: 4),
                SkeletonBlock(
                  width: LoadingStyle.navLabelWidth,
                  height: LoadingStyle.navLabelHeight,
                  radius: LoadingStyle.pillRadius,
                ),
              ],
            ),
        ],
      ),
    );
  }
}
