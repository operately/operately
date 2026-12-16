import { Node } from "@tiptap/core";
import { ReactNodeViewRenderer } from "@tiptap/react";

import { BlobView } from "./BlobView";
import { createDropFilePlugin } from "./DropFilePlugin";
import { createPasteFilePlugin } from "./PasteFilePlugin";
import { UploadFileFn } from "../useEditor";
import { PasteHtmlImagesPlugin } from "./PasteHtmlImagesPlugin";

export function isUploadInProgress(doc: any) {
  let result = false;

  doc.descendants((node: any) => {
    if (node.type.name === "blob" && node.attrs.status === "uploading") {
      result = true;
      return false; // stop searching, we found what we're looking for
    }

    return true;
  });

  return result;
}

interface BlobOptions {
  uploadFile?: UploadFileFn;
  editable?: boolean;
  thumbnail?: boolean;
}

const BlobExtension = Node.create<BlobOptions>({
  name: "blob",
  inline: true,
  group: "inline",
  draggable: true,

  addAttributes: () => ({
    src: {},
    alt: { default: null },
    title: { default: null },
    id: { default: null },
    status: { default: "uploading" },
    filetype: { default: null },
    filesize: { default: null },
    width: { default: null },
    height: { default: null },
    progress: { default: 0 },
  }),

  parseHTML: () => [
    {
      tag: "img[src]",
      getAttrs: (dom) => {
        if (typeof dom === "string") return {};
        const element = dom as HTMLImageElement;

        return {
          src: element.getAttribute("src"),
          title: element.getAttribute("title"),
          alt: element.getAttribute("alt"),
        };
      },
    },
  ],

  renderHTML: ({ HTMLAttributes }) => {
    return [
      "div",
      { class: "blob-container" },
      // TipTap briefly renders this fallback when it removes the React node views.
      ["img", { loading: "lazy", ...HTMLAttributes }],
      ["div", { class: "footer" }, ["span", { class: "title" }, HTMLAttributes.alt ?? HTMLAttributes.title ?? ""]],
    ];
  },

  addNodeView: () => {
    return ReactNodeViewRenderer(BlobView);
  },

  addProseMirrorPlugins() {
    const { uploadFile, editable } = this.options;

    if (!editable) {
      return [PasteHtmlImagesPlugin];
    }

    if (!uploadFile) {
      console.warn("BlobExtension: uploadFile function not provided. File upload functionality will be disabled.");
      return [PasteHtmlImagesPlugin];
    }

    return [createPasteFilePlugin(uploadFile), PasteHtmlImagesPlugin, createDropFilePlugin(uploadFile)];
  },
});

export default BlobExtension;
