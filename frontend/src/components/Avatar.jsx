import React, { useState, useEffect } from 'react';
import { getInitials } from '../api/client';

/**
 * Reusable circular profile avatar with automatic initials fallback.
 * Keeps portrait photos & organization emblems crisp with no heavy tinting.
 */
export default function Avatar({ src, name, size = 'md', style }) {
  const [imgFailed, setImgFailed] = useState(false);

  useEffect(() => {
    setImgFailed(false);
  }, [src]);

  const sizeClass = size === 'sm' ? 'avatar avatar-sm' : size === 'lg' ? 'avatar avatar-lg' : 'avatar';

  if (src && !imgFailed) {
    return (
      <div className={`${sizeClass} avatar-photo`} style={style}>
        <img
          src={src}
          alt={name || 'Profile picture'}
          loading="lazy"
          onError={() => setImgFailed(true)}
        />
      </div>
    );
  }

  return (
    <div className={sizeClass} style={style} aria-label={name || 'Avatar'}>
      {getInitials(name)}
    </div>
  );
}
