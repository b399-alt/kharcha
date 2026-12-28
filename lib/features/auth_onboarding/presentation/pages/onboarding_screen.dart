import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import '../../../../core/constants/colors.dart';
import '../../../../core/constants/typography.dart';
import '../widgets/guest_start_sheet.dart';
import 'login_screen.dart';

class _OnboardingSlideData {
  final IconData icon;
  final String title;
  final String body;

  const _OnboardingSlideData({
    required this.icon,
    required this.title,
    required this.body,
  });
}

const _slides = [
  _OnboardingSlideData(
    icon: FeatherIcons.mapPin,
    title: 'Leave a shop. Get a nudge.',
    body:
        'When you leave a café, supermarket, or mall, Kharcha sends you a quick notification. Location, time, and category — already handled.',
  ),
  _OnboardingSlideData(
    icon: FeatherIcons.bell,
    title: "One number. That's it.",
    body:
        'Just type what you spent. Nothing else. We remember the where and when for you.',
  ),
  _OnboardingSlideData(
    icon: FeatherIcons.barChart2,
    title: 'See where money goes',
    body:
        'Daily summaries, spending heatmaps, weekly digests — all automatic. You just live your life.',
  ),
];

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  /// Jumps to the last slide, where both ways to start are offered.
  void _skip() {
    _pageController.animateToPage(
      _slides.length - 1,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _onNext() {
    if (_currentPage == _slides.length - 1) {
      startWithoutAccount(context);
    } else {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLastSlide = _currentPage == _slides.length - 1;

    return Scaffold(
      backgroundColor: KharchaColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 8, top: 8),
                child: TextButton(
                  onPressed: isLastSlide ? null : _skip,
                  child: Text(
                    'Skip',
                    style: KharchaTypography.body.copyWith(
                      color: isLastSlide
                          ? Colors.transparent
                          : KharchaColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (index) => setState(() => _currentPage = index),
                itemBuilder: (context, index) {
                  final slide = _slides[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            color: KharchaColors.surface,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Icon(
                            slide.icon,
                            size: 40,
                            color: KharchaColors.primary,
                          ),
                        ),
                        const SizedBox(height: 32),
                        Text(
                          slide.title,
                          textAlign: TextAlign.center,
                          style: KharchaTypography.titleLarge,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          slide.body,
                          textAlign: TextAlign.center,
                          style: KharchaTypography.body.copyWith(
                            color: KharchaColors.textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _slides.length,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  height: 8,
                  width: _currentPage == index ? 24 : 8,
                  decoration: BoxDecoration(
                    color: _currentPage == index
                        ? KharchaColors.primary
                        : KharchaColors.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _onNext,
                      child: Text(isLastSlide ? 'Start using Kharcha' : 'Next'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Always takes its space, so the slides don't jump.
                  Visibility(
                    visible: isLastSlide,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: TextButton(
                      onPressed: () => openLogin(context),
                      child: const Text('Log in or sign up'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
