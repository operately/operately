import { Activity } from "@/api";
import { Paths } from "@/routes/paths";
import handler from "./index";

it("opens the discussion linked from the feed event", () => {
  const paths = { goalDiscussionPath: (id: string) => `/goal-discussions/${id}` } as Paths;
  const activity = { id: "event", content: { discussion: { id: "message" } } } as Activity;
  expect(handler.pagePath(paths, activity)).toBe("/goal-discussions/message");
});
