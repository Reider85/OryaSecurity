(function () {
  'use strict';

  var STORAGE_THEME = 'orya-theme';
  var STORAGE_STATS = 'orya-repo-stats';
  var STATS_TTL_MS = 10 * 60 * 1000;
  var REPO_API = 'https://api.github.com/repos/Reider85/OryaSecurity';

  var root = document.documentElement;

  /* Theme toggle */
  var themeToggle = document.getElementById('theme-toggle');

  function currentTheme() {
    var explicit = root.getAttribute('data-theme');
    if (explicit === 'light' || explicit === 'dark') {
      return explicit;
    }
    return window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches
      ? 'dark'
      : 'light';
  }

  if (themeToggle) {
    themeToggle.addEventListener('click', function () {
      var next = currentTheme() === 'dark' ? 'light' : 'dark';
      root.setAttribute('data-theme', next);
      try {
        localStorage.setItem(STORAGE_THEME, next);
      } catch (e) {}
    });
  }

  /* Copy buttons */
  function fallbackCopy(text) {
    var area = document.createElement('textarea');
    area.value = text;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.opacity = '0';
    document.body.appendChild(area);
    area.select();
    var ok = false;
    try {
      ok = document.execCommand('copy');
    } catch (e) {}
    document.body.removeChild(area);
    return ok;
  }

  function copyText(text) {
    if (navigator.clipboard && window.isSecureContext) {
      return navigator.clipboard.writeText(text).then(
        function () { return true; },
        function () { return fallbackCopy(text); }
      );
    }
    return Promise.resolve(fallbackCopy(text));
  }

  var copyButtons = document.querySelectorAll('[data-copy]');
  Array.prototype.forEach.call(copyButtons, function (button) {
    var initialLabel = null;
    var resetTimer = null;

    button.addEventListener('click', function () {
      var container = button.closest('.code-block');
      var code = container ? container.querySelector('pre code') : null;
      if (!code) {
        return;
      }
      var label = button.querySelector('span');
      if (label && initialLabel === null) {
        initialLabel = label.textContent;
      }
      copyText(code.textContent).then(function (ok) {
        if (label) {
          label.textContent = ok ? 'Copied' : 'Failed';
        }
        button.classList.toggle('copied', ok);
        if (resetTimer) {
          clearTimeout(resetTimer);
        }
        resetTimer = setTimeout(function () {
          if (label && initialLabel !== null) {
            label.textContent = initialLabel;
          }
          button.classList.remove('copied');
        }, 1800);
      });
    });
  });

  /* Repository stats */
  function formatNumber(value) {
    if (typeof value !== 'number' || !isFinite(value)) {
      return null;
    }
    try {
      return new Intl.NumberFormat('en', { notation: 'compact', maximumFractionDigits: 1 }).format(value);
    } catch (e) {
      return String(value);
    }
  }

  function renderStats(stats) {
    var stars = formatNumber(stats.stargazers_count);
    var forks = formatNumber(stats.forks_count);
    var issues = formatNumber(stats.open_issues_count);

    if (stars !== null) {
      Array.prototype.forEach.call(document.querySelectorAll('[data-stars]'), function (el) {
        el.textContent = stars;
      });
      Array.prototype.forEach.call(document.querySelectorAll('[data-star-link]'), function (el) {
        el.setAttribute('aria-label', 'Star OryaSecurity on GitHub (' + stats.stargazers_count + ' stars)');
      });
    }
    if (forks !== null) {
      Array.prototype.forEach.call(document.querySelectorAll('[data-forks]'), function (el) {
        el.textContent = forks;
      });
    }
    if (issues !== null) {
      Array.prototype.forEach.call(document.querySelectorAll('[data-issues]'), function (el) {
        el.textContent = issues;
      });
    }
  }

  function readCachedStats() {
    try {
      var raw = localStorage.getItem(STORAGE_STATS);
      if (!raw) {
        return null;
      }
      var parsed = JSON.parse(raw);
      if (!parsed || !parsed.data || typeof parsed.ts !== 'number') {
        return null;
      }
      if (Date.now() - parsed.ts > STATS_TTL_MS) {
        return null;
      }
      return parsed.data;
    } catch (e) {
      return null;
    }
  }

  function cacheStats(data) {
    try {
      localStorage.setItem(STORAGE_STATS, JSON.stringify({ ts: Date.now(), data: data }));
    } catch (e) {}
  }

  function loadStats() {
    var cached = readCachedStats();
    if (cached) {
      renderStats(cached);
      return;
    }

    fetch(REPO_API, { headers: { Accept: 'application/vnd.github+json' } })
      .then(function (response) {
        if (!response.ok) {
          throw new Error('GitHub API responded with ' + response.status);
        }
        return response.json();
      })
      .then(function (data) {
        var stats = {
          stargazers_count: data.stargazers_count,
          forks_count: data.forks_count,
          open_issues_count: data.open_issues_count
        };
        renderStats(stats);
        cacheStats(stats);
      })
      .catch(function () {
        /* Keep the neutral dashes when the API is unavailable or rate-limited. */
      });
  }

  loadStats();

  /* Footer year */
  var year = document.getElementById('year');
  if (year) {
    year.textContent = String(new Date().getFullYear());
  }
})();
