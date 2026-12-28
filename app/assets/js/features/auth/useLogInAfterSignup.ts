import { useNavigate } from "react-router";
import { logIn } from "@/routes/auth";

export function useLogInAfterSignup() {
  const navigate = useNavigate();

  return async (email: string, password: string, redirectTo: string) => {
    const result = await logIn(email, password, { redirectTo });
    if (result === "rate_limited") {
      // The code or invitation is already consumed. A document request for /log_in
      // would hit the same IP limit, so switch pages within the app.
      await navigate(`/log_in?redirect_to=${encodeURIComponent(redirectTo)}`, {
        replace: true,
        state: { rateLimited: true },
      });
    }
  };
}
