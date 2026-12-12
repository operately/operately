import axios, { type AxiosError } from "axios";

interface InviteLinkDomainErrorResponse {
  message?: string;
  details?: { code?: string };
}

export function isInvalidInviteLinkDomainsError(error: unknown): error is AxiosError<InviteLinkDomainErrorResponse> {
  return (
    axios.isAxiosError(error) &&
    error.response?.status === 400 &&
    error.response.data?.details?.code === "invalid_invite_link_domains"
  );
}
