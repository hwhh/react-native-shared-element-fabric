import { readFileSync } from "node:fs";

describe("package boundary", () => {
  const packageJson = JSON.parse(readFileSync("package.json", "utf8"));

  it("keeps Reanimated optional and isolated to its subpath", () => {
    const rootSource = readFileSync("src/index.tsx", "utf8");
    expect(rootSource).not.toContain("reanimated");
    expect(packageJson.exports["./reanimated"]).toBeDefined();
    expect(
      packageJson.peerDependenciesMeta["react-native-reanimated"].optional
    ).toBe(true);
  });

  it("ships compiled Node exports while retaining source for Metro codegen", () => {
    expect(packageJson.main).toBe("build/index.js");
    expect(packageJson.types).toBe("build/index.d.ts");
    expect(packageJson["react-native"]).toBe("src/index.tsx");
  });
});
