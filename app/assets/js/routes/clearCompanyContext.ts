import Api from "@/api";
import * as Socket from "@/api/socket";

export function clearCompanyContext() {
  Api.default.setHeaders({});
  Socket.setHeaders({});
}
