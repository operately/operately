import { createContext } from "react";
import type { createBrowserRouter } from "react-router";

type AppRouter = Pick<ReturnType<typeof createBrowserRouter>, "state" | "subscribe">;

export const DesktopLinkLandingPage = createContext<(() => string | undefined) | undefined>(undefined);

// Capture the first committed location after the router follows any initial redirects.
export function trackDesktopLinkLandingPage(router: AppRouter) {
  let landingKey = router.state.initialized ? router.state.location.key : undefined;
  if (landingKey === undefined) {
    const unsubscribe = router.subscribe((state) => {
      if (!state.initialized) return;
      landingKey = state.location.key;
      unsubscribe();
    });
  }
  return () => landingKey;
}
