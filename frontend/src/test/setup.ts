import "@testing-library/jest-dom/vitest";
import { cleanup } from "@testing-library/react";
import { afterEach, beforeEach, vi } from "vitest";

// Mantine asks for these, and jsdom has neither.
window.matchMedia = (media) => Object.assign(new EventTarget(), { matches: false, media, onchange: null }) as MediaQueryList;
window.ResizeObserver = class {
  observe() { /* Nothing has a size here. */ }
  unobserve() { /* Nor here. */ }
  disconnect() { /* Nor here. */ }
};
window.scrollTo = () => undefined;

// In every test, today is June 15, 2026.
beforeEach(() => {
  localStorage.clear();
  vi.useFakeTimers({ toFake: ["Date"], now: new Date("2026-06-15T12:00:00Z") });
});

afterEach(() => {
  vi.useRealTimers();
  cleanup();
});
