import type { ProfileContactMethod } from "../ApiTypes";

const profileHosts = {
  linkedin: /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)*linkedin\.com$/i,
  x: /^(?:www\.)?(?:x|twitter)\.com$/i,
};

export function isGitHubUsername(value: string) {
  return value.length <= 39 && /^[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*$/.test(value);
}

export function contactMethodLink({ type, value }: Pick<ProfileContactMethod, "type" | "value">): string | null {
  const phone = /^\+?[\d(). -]+$/.test(value) ? value.replace(/[^\d+]/g, "") : "";
  const hasPhone = /\d/.test(phone);
  const email = /^[^\s@?/#%&]+@[^\s@?/#%&]+\.[^\s@?/#%&]+$/.test(value);
  const username = value.replace(/^@/, "");

  switch (type) {
    case "phone":
      return hasPhone ? `tel:${phone}` : null;
    case "email":
      return email ? `mailto:${encodeURIComponent(value).replace("%40", "@")}` : null;
    case "whatsapp":
      return hasPhone ? `https://wa.me/${phone.replace(/^\+/, "")}` : webLink(value);
    case "telegram":
      return /^\w{1,32}$/.test(username) ? `https://t.me/${username}` : webLink(value);
    case "signal":
      return hasPhone && phone.startsWith("+") ? `https://signal.me/#p/${phone}` : webLink(value);
    case "discord":
      return /^\d{17,20}$/.test(value) ? `https://discord.com/users/${value}` : webLink(value);
    case "microsoft_teams":
      return email ? `https://teams.microsoft.com/l/chat/0/0?users=${encodeURIComponent(value)}` : webLink(value);
    case "github":
      return isGitHubUsername(value) ? `https://github.com/${value}` : null;
    case "linkedin":
    case "x":
      return profileLink(type, value.trim());
    default:
      return webLink(value);
  }
}

function profileLink(type: keyof typeof profileHosts, value: string): string | null {
  // URL accepts shorthand and silently repairs some inputs that the server rejects.
  const hasAuthorityAndPath = /^https?:\/\/[a-z0-9.-]+(?::\d*)?\//i.test(value);
  const hasInvalidSyntax = /[^a-z0-9._~!$&'()*+,;=:@%/?#-]|%(?![a-f0-9]{2})|#.*#/i.test(value);
  if (value.length > 2048 || !hasAuthorityAndPath || hasInvalidSyntax) return null;

  const url = webUrl(value);
  if (!url || url.pathname === "/" || !profileHosts[type].test(url.hostname)) return null;

  return value;
}

function webLink(value: string) {
  return webUrl(value)?.href ?? null;
}

function webUrl(value: string) {
  if (!/^https?:\/\//i.test(value)) return null;

  try {
    const url = new URL(value);
    if (!url.hostname || url.username || url.password) return null;
    return url;
  } catch {
    return null;
  }
}
