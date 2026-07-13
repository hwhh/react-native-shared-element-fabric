"use strict";

const FORBIDDEN_PACKAGE_PATHS = Object.freeze([
  "android/build/",
  "android/src/test/",
  "android/.project",
  "android/.settings/",
  "build/src/",
]);

function findForbiddenPackagePath(paths) {
  for (const path of paths) {
    const isForbidden = FORBIDDEN_PACKAGE_PATHS.some((forbiddenPath) =>
      forbiddenPath.endsWith("/")
        ? path.startsWith(forbiddenPath)
        : path === forbiddenPath
    );

    if (isForbidden) {
      return path;
    }
  }

  return undefined;
}

module.exports = {
  FORBIDDEN_PACKAGE_PATHS,
  findForbiddenPackagePath,
};
