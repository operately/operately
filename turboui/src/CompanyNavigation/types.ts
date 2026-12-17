import type { BrowserDesktopLinksProps } from "../BrowserDesktopLinks";
import type { GlobalSearch } from "../GlobalSearch";

export interface CompanyNavigationPerson {
  id: string;
  fullName: string;
  email: string;
  avatarUrl?: string | null;
}

export interface CompanyNavigationUpdate {
  /** Version to update to, formatted for display (e.g. "v1.8"). */
  version: string;
  /** Where the badge points. Defaults to the public releases page. */
  link?: string;
}

export interface CompanyNavigationLinks {
  home: string;
  workMap: string;
  profile: string;
  review: string;
  people: string;
  notifications: string;
  account: string;
  companyAdmin: string;
  adminPanel: string;
  lobby: string;
  newCompany: string;
  newGoal: string;
  newProject: string;
  newSpace: string;
  invitePeople: string;
  profileEdit: string;
  accountSettings: string;
  accountNotifications: string;
  accountSecurity: string;
  accountApiTokens: string;
  accountMcpConnections: string;
}

export interface CompanyNavigationProps {
  browserDesktopLinks?: BrowserDesktopLinksProps;
  desktopAccounts?: {
    accounts: CompanyNavigationPerson[];
    currentAccountId: string;
    onAdd: () => void;
    onSwitch: (id: string) => void;
    onOpenChooser: () => void;
  };
  companyName: string;
  companyCount?: number;
  isSiteAdmin: boolean;
  me: CompanyNavigationPerson;
  links: CompanyNavigationLinks;
  activeSection?: "home" | "workMap" | "profile" | "review";
  workMapV2Enabled?: boolean;
  canViewCompanyDirectory: boolean;
  canAddGoal: boolean;
  canAddProject: boolean;
  canAddSpace: boolean;
  canInvitePeople: boolean;
  unreadNotificationCount: number;
  reviewCount: number;
  availableUpdate?: CompanyNavigationUpdate | null;
  showCurrentVersion?: boolean;
  discordUrl: string;
  contactUsHref: string;
  onOpenKeyboardShortcuts: () => void;
  onLogOut: () => void;
  search: GlobalSearch.SearchFn;
  onNavigate: (link: string) => void;
  fullTextSearchPath?: (query: string) => string;
}
