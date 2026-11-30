import type { ReactionEntityType, ReactionParentType } from "@/api";

export type Entity = {
  id: string;
  type: ReactionEntityType;
  parentType?: ReactionParentType;
};
