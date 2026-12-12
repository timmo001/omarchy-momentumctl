import { docsConfig } from "@timmo001/docs-kit/blume";
import { defineConfig } from "blume";

export default defineConfig(
  docsConfig({
    title: "Momentum",
    description:
      "A CLI and Omarchy panel for Sennheiser Momentum 4 headphones.",
    site: "momentumctl.timmo.dev",
    github: { owner: "timmo001", repo: "omarchy-momentumctl" },
    // The repository doesn't cut releases, so there's no changelog to read
    releases: false,
    navigation: {
      sidebar: ["/", "/install", "/cli", "/panel", "/agents"],
    },
  }),
);
