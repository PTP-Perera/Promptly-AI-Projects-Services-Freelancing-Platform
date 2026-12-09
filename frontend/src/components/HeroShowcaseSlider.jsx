import React, { useState, useRef } from 'react';
import { ArrowRight, ChevronLeft, ChevronRight } from 'lucide-react';

const SLIDES = [
  {
    id: 'hire',
    pill: 'Hire',
    image: '/images/hero-slide-1.jpg',
    titleLines: ['Work at the speed', 'of your ambition'],
    subtitle:
      'Hire experts who use AI to amplify their talent, turning complex work into high impact business outcomes',
  },
  {
    id: 'work',
    pill: 'Work',
    image: '/images/hero-slide-2.jpg',
    titleLines: ['Hire talent. Build faster.'],
    subtitle:
      'Find skilled freelancers for web development, design, marketing, and AI-powered projects.',
  },
];

/**
 * Top showcase banner positioned above the fixed background video loop.
 * Supports:
 *  - Moving cursor right-to-left across the banner (switches to Slide 2)
 *    and left-to-right (switches back to Slide 1)
 *  - Pointer drag / touch swipe right-to-left & left-to-right
 *  - Clicking the "Hire" / "Work" pill toggle or arrow/dot controls
 */
export default function HeroShowcaseSlider({ onGetStarted }) {
  const [activeIndex, setActiveIndex] = useState(0);
  const bannerRef = useRef(null);

  // Track smooth cursor sweep (right -> left or left -> right)
  const sweepAnchorRef = useRef({ relX: null, time: 0, cooldownUntil: 0 });
  // Track click/touch drag swipe
  const dragStartXRef = useRef(null);

  function goToSlide(idx) {
    setActiveIndex(idx);
    sweepAnchorRef.current.cooldownUntil = Date.now() + 850;
    sweepAnchorRef.current.relX = null;
  }

  function handleMouseMove(e) {
    if (!bannerRef.current) return;
    const now = Date.now();
    if (now < sweepAnchorRef.current.cooldownUntil) return;

    const rect = bannerRef.current.getBoundingClientRect();
    if (rect.width <= 0) return;
    const relX = (e.clientX - rect.left) / rect.width;

    const anchor = sweepAnchorRef.current;

    if (activeIndex === 0) {
      // Establish right-side anchor when cursor is in right zone
      if (relX >= 0.62) {
        anchor.relX = relX;
        anchor.time = now;
      } else if (
        anchor.relX !== null &&
        anchor.relX >= 0.62 &&
        relX <= 0.36 &&
        now - anchor.time <= 1100
      ) {
        // Cursor swept right -> left: advance to second image & sentence
        goToSlide(1);
      }
    } else if (activeIndex === 1) {
      // Establish left-side anchor when cursor is in left zone
      if (relX <= 0.38) {
        anchor.relX = relX;
        anchor.time = now;
      } else if (
        anchor.relX !== null &&
        anchor.relX <= 0.38 &&
        relX >= 0.64 &&
        now - anchor.time <= 1100
      ) {
        // Cursor swept left -> right: return to first image & sentence
        goToSlide(0);
      }
    }
  }

  function handlePointerDown(e) {
    dragStartXRef.current = e.clientX;
  }

  function handlePointerUp(e) {
    if (dragStartXRef.current === null) return;
    const dx = e.clientX - dragStartXRef.current;
    dragStartXRef.current = null;
    if (dx < -45 && activeIndex < SLIDES.length - 1) {
      goToSlide(activeIndex + 1);
    } else if (dx > 45 && activeIndex > 0) {
      goToSlide(activeIndex - 1);
    }
  }

  const current = SLIDES[activeIndex];

  return (
    <div className="showcase-outer">
      <div className="container">
        <div
          ref={bannerRef}
          className="showcase-banner"
          onMouseMove={handleMouseMove}
          onPointerDown={handlePointerDown}
          onPointerUp={handlePointerUp}
        >
          {/* Sliding Background Images Track (Right-to-Left slide motion) */}
          <div
            className="showcase-track"
            style={{ transform: `translateX(-${activeIndex * 100}%)` }}
          >
            {SLIDES.map((s) => (
              <div key={s.id} className="showcase-slide">
                <img src={s.image} alt={s.titleLines.join(' ')} draggable={false} />
                <div className="showcase-scrim" />
              </div>
            ))}
          </div>

          {/* Foreground Overlay Content (matches Upwork reference layout, font, sizes & colours) */}
          <div className="showcase-content">
            {/* Hire / Work Pill Toggle */}
            <div className="showcase-pill-switch" role="tablist" aria-label="Hero mode">
              {SLIDES.map((s, idx) => (
                <button
                  key={s.id}
                  type="button"
                  role="tab"
                  aria-selected={activeIndex === idx}
                  className={`showcase-pill-option ${activeIndex === idx ? 'active' : ''}`}
                  onClick={(e) => {
                    e.stopPropagation();
                    goToSlide(idx);
                  }}
                >
                  {s.pill}
                </button>
              ))}
            </div>

            {/* Animated Copy Block */}
            <div key={current.id} className="showcase-copy">
              <h1 className="showcase-heading">
                {current.titleLines.map((line, i) => (
                  <React.Fragment key={line}>
                    {line}
                    {i < current.titleLines.length - 1 && <br />}
                  </React.Fragment>
                ))}
              </h1>
              <p className="showcase-subtitle">{current.subtitle}</p>
            </div>

            {/* Glowing Green "Get started ->" Pill CTA */}
            <div>
              <button
                type="button"
                className="showcase-cta-btn"
                onClick={(e) => {
                  e.stopPropagation();
                  onGetStarted?.(current.id);
                }}
              >
                <span>Get started</span>
                <ArrowRight size={18} />
              </button>
            </div>
          </div>

          {/* Subtle Slide Controls & Indicators */}
          <div className="showcase-controls">
            <button
              type="button"
              className="showcase-nav-arrow"
              aria-label="Previous slide"
              disabled={activeIndex === 0}
              onClick={(e) => {
                e.stopPropagation();
                if (activeIndex > 0) goToSlide(activeIndex - 1);
              }}
            >
              <ChevronLeft size={16} />
            </button>
            <div className="showcase-dots">
              {SLIDES.map((s, idx) => (
                <button
                  key={s.id}
                  type="button"
                  aria-label={`Slide ${idx + 1}`}
                  className={`showcase-dot ${activeIndex === idx ? 'active' : ''}`}
                  onClick={(e) => {
                    e.stopPropagation();
                    goToSlide(idx);
                  }}
                />
              ))}
            </div>
            <button
              type="button"
              className="showcase-nav-arrow"
              aria-label="Next slide"
              disabled={activeIndex === SLIDES.length - 1}
              onClick={(e) => {
                e.stopPropagation();
                if (activeIndex < SLIDES.length - 1) goToSlide(activeIndex + 1);
              }}
            >
              <ChevronRight size={16} />
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
