// RpAdmin — Dev By Royalputo
// Lightweight CSS-3D interactions (no third-party scripts, CSP-safe).

const reduced = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;
let cursorEffectBound = false;
let browserGuardBound = false;

function bindCursorEffect() {
  if (cursorEffectBound) return;

  const cursor = document.createElement("span");
  cursor.className = "cursor-aura";
  cursor.setAttribute("aria-hidden", "true");
  document.body.append(cursor);
  cursorEffectBound = true;

  let frame = 0;
  document.addEventListener(
    "pointermove",
    (event) => {
      if (event.pointerType !== "mouse") return;
      if (frame) cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        cursor.style.transform = `translate3d(${event.clientX}px, ${event.clientY}px, 0) translate(-50%, -50%)`;
        cursor.classList.add("is-visible");
        const target = event.target instanceof Element ? event.target : null;
        cursor.classList.toggle(
          "is-interactive",
          !!target?.closest("a, button, [role='button'], input, select, textarea, [data-tilt]")
        );
        frame = 0;
      });
    },
    { passive: true }
  );
  document.addEventListener("pointerout", (event) => {
    if (!event.relatedTarget) cursor.classList.remove("is-visible");
  });
}

function bindBrowserGuard() {
  if (browserGuardBound) return;
  browserGuardBound = true;

  document.addEventListener("contextmenu", (event) => event.preventDefault());
  document.addEventListener(
    "keydown",
    (event) => {
      const key = event.key.toLowerCase();
      const devToolsShortcut =
        event.key === "F12" ||
        ((event.ctrlKey || event.metaKey) && event.shiftKey && ["i", "j", "c"].includes(key)) ||
        ((event.ctrlKey || event.metaKey) && !event.shiftKey && key === "u");
      if (!devToolsShortcut) return;
      event.preventDefault();
      event.stopPropagation();
    },
    true
  );
}

function bindTilt(root) {
  root.querySelectorAll("[data-tilt]").forEach((card) => {
    if (card.dataset.tiltBound) return;
    card.dataset.tiltBound = "1";
    const strength = Number(card.dataset.tilt) || 6;

    card.addEventListener(
      "pointermove",
      (event) => {
        const rect = card.getBoundingClientRect();
        const px = (event.clientX - rect.left) / rect.width - 0.5;
        const py = (event.clientY - rect.top) / rect.height - 0.5;
        card.style.transform =
          `perspective(900px) rotateX(${(-py * strength).toFixed(2)}deg) ` +
          `rotateY(${(px * strength).toFixed(2)}deg) translateZ(8px)`;
      },
      { passive: true }
    );

    card.addEventListener("pointerleave", () => {
      card.style.transform = "";
    });
  });
}

function bindHeroParallax(root) {
  const scene = root.querySelector(".landing-hero");
  const target = root.querySelector(".hero-logo-wrap");
  if (!scene || !target) return;

  scene.addEventListener(
    "pointermove",
    (event) => {
      const x = event.clientX / window.innerWidth - 0.5;
      const y = event.clientY / window.innerHeight - 0.5;
      target.style.transform =
        `perspective(900px) rotateX(${(-y * 10).toFixed(2)}deg) ` +
        `rotateY(${(x * 14).toFixed(2)}deg) translate3d(${x * 10}px, ${y * 8}px, 0)`;
    },
    { passive: true }
  );

  scene.addEventListener("pointerleave", () => {
    target.style.transform = "";
  });
}

// Scroll-in reveal for landing sections (CSS transitions to the .in class).
function bindReveal(root) {
  const targets = root.querySelectorAll(".reveal");
  if (!targets.length) return;
  if (!("IntersectionObserver" in window)) {
    targets.forEach((t) => t.classList.add("in"));
    return;
  }
  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add("in");
          observer.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.12 }
  );
  targets.forEach((t) => observer.observe(t));
}

export function initEffects(root) {
  bindBrowserGuard();
  bindCursorEffect();
  if (reduced()) {
    root.querySelectorAll(".reveal").forEach((t) => t.classList.add("in"));
    return;
  }
  bindTilt(root);
  bindHeroParallax(root);
  bindReveal(root);
}

export function pageTransition(root) {
  if (reduced()) return;
  root.classList.remove("page-enter");
  void root.offsetWidth;
  root.classList.add("page-enter");
}
