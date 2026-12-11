import React from "react";

import { CommentSection, type CommentSectionProps } from "../CommentSection";
import { DocumentTitle } from "../DocumentTitle";
import { Spacer } from "../Spacer";
import { CurrentSubscriptions } from "../Subscriptions";

interface ReadingContentProps {
  title: DocumentTitle.Props;
  children: React.ReactNode;
  reactions?: React.ReactNode;
  comments?: CommentSectionProps;
  subscriptions?: CurrentSubscriptions.Props;
}

export function ReadingContent({ title, children, reactions, comments, subscriptions }: ReadingContentProps) {
  return (
    <>
      <DocumentTitle {...title} />
      <Spacer size={4} />
      {children}

      {reactions && (
        <>
          <Spacer size={2} />
          {reactions}
        </>
      )}

      {comments && (
        <>
          <Spacer size={4} />
          <div className="border-t border-stroke-base mt-8" />
          <CommentSection {...comments} />
        </>
      )}

      {subscriptions && (
        <>
          <div className="border-t border-stroke-base mt-16 mb-8" />
          <CurrentSubscriptions {...subscriptions} />
        </>
      )}
    </>
  );
}
