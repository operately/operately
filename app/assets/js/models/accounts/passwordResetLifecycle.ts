import { requestPasswordResetMutationOptions, resetPasswordMutationOptions } from "@/api";
import { useMutation } from "@tanstack/react-query";

export function useRequestPasswordReset() {
  return useMutation({ ...requestPasswordResetMutationOptions(), gcTime: 0, retry: false });
}

export function useResetPassword() {
  return useMutation({ ...resetPasswordMutationOptions(), gcTime: 0, retry: false });
}
