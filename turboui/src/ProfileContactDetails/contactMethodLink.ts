import type { ProfileContactMethod } from "../ApiTypes";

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
      return value.length <= 39 && /^[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*$/.test(value)
        ? `https://github.com/${value}`
        : null;
    default:
      return webLink(value);
  }
}

function webLink(value: string) {
  if (!/^https?:\/\//i.test(value)) return null;

  try {
    const url = new URL(value);
    if (!url.hostname || url.username || url.password) return null;
    return url.href;
  } catch {
    return null;
  }
}
