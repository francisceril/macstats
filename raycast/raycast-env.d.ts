/// <reference types="@raycast/api">

/* 🚧 🚧 🚧
 * This file is auto-generated from the extension's manifest.
 * Do not modify manually. Instead, update the `package.json` file.
 * 🚧 🚧 🚧 */

/* eslint-disable @typescript-eslint/ban-types */

type ExtensionPreferences = {}

/** Preferences accessible in all the extension's commands */
declare type Preferences = ExtensionPreferences

declare namespace Preferences {
  /** Preferences accessible in the `stats` command */
  export type Stats = ExtensionPreferences & {}
  /** Preferences accessible in the `menu-bar` command */
  export type MenuBar = ExtensionPreferences & {}
}

declare namespace Preferences {
  namespace Widgets {
    export type SystemStats = ExtensionPreferences & {}
    export type SystemHistory = ExtensionPreferences & {}
  }
}

declare namespace Arguments {
  /** Arguments passed to the `stats` command */
  export type Stats = {}
  /** Arguments passed to the `menu-bar` command */
  export type MenuBar = {}
}

