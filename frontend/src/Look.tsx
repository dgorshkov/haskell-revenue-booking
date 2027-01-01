import { Alert, Badge, Button, createTheme, Drawer, Input, InputWrapper, MantineProvider, Modal, type CSSVariablesResolver, type MantineColorsTuple } from "@mantine/core";
import type { ReactNode } from "react";
import classes from "./Look.module.css";

// The colours and sizes are those of https://demo.mercury.com. Each list goes from light to dark,
// with the tint behind a label second, and the ends of the two greys are the surfaces and the text of the light and the dark page.
const indigo: MantineColorsTuple = ["#eef0fd", "#eef0fd", "#dde1fb", "#a3aef5", "#8da4f5", "#6b7df0", "#5266eb", "#4354c8", "#3545a5", "#2b388a"];
const gray: MantineColorsTuple = ["#fbfcfd", "#f4f5f9", "#eceef2", "#e3e4ea", "#c3c3cc", "#9d9da8", "#70707d", "#535461", "#363644", "#1e1e2a"];
const dark: MantineColorsTuple = ["#ffffff", "#dddde5", "#aeaeb9", "#70707d", "#363644", "#2b2b39", "#1e1e2a", "#171721", "#10101a", "#0b0b12"];
const orange: MantineColorsTuple = ["#ffe3d6", "#f9ede5", "#fcdcca", "#fc9b6f", "#ef8352", "#d9652a", "#c45000", "#b34900", "#a44200", "#a44200"];
const teal: MantineColorsTuple = ["#d3ecf1", "#e5f2f4", "#c9e6ec", "#77becf", "#4aa9bd", "#1f95ac", "#007f95", "#006f82", "#005f70", "#004f5d"];
const green: MantineColorsTuple = ["#d3f0e0", "#e6f3ec", "#c8e6d6", "#6fc79a", "#46b37e", "#2a9d68", "#188554", "#127347", "#0d613b", "#09502f"];

const theme = createTheme({
  primaryColor: "indigo",
  primaryShade: 6,
  colors: { indigo, gray, dark, orange, teal, green },
  black: "#1e1e2a",
  fontFamily: '"Inter Variable", system-ui, -apple-system, "Segoe UI", sans-serif',
  fontSizes: { xs: "0.8125rem", sm: "0.9375rem", md: "1rem", lg: "1.0625rem", xl: "1.25rem" },
  headings: {
    fontWeight: "450",
    sizes: {
      h1: { fontSize: "1.75rem", lineHeight: "1.3" },
      h2: { fontSize: "1.0625rem", lineHeight: "1.5", fontWeight: "500" },
    },
  },
  defaultRadius: "md",
  radius: { xs: "4px", sm: "6px", md: "8px", lg: "12px", xl: "9999px" },
  cursorType: "pointer",
  components: {
    Alert: Alert.extend({ defaultProps: { radius: "lg" } }),
    Badge: Badge.extend({ defaultProps: { radius: "xs", variant: "light", size: "lg" }, classNames: { root: classes.badge } }),
    Button: Button.extend({ defaultProps: { radius: "xl" }, classNames: { root: classes.button } }),
    Drawer: Drawer.extend({ defaultProps: { overlayProps: { backgroundOpacity: 0.3 } }, classNames: { title: classes.title } }),
    Modal: Modal.extend({ defaultProps: { overlayProps: { backgroundOpacity: 0.3 } }, classNames: { title: classes.title } }),
    InputWrapper: InputWrapper.extend({ classNames: { label: classes.label } }),
    Input: Input.extend({ classNames: { input: classes.input } }),
  },
});

const variables: CSSVariablesResolver = () => ({
  variables: {},
  light: {
    "--mantine-color-dimmed": "var(--mantine-color-gray-7)",
    "--mantine-color-placeholder": "var(--mantine-color-gray-6)",
    "--mantine-color-default-border": "#d5d6df",
    "--mantine-color-error": "#b3261e",
    "--hairline": "var(--mantine-color-gray-2)",
    "--sunken": "var(--mantine-color-gray-0)",
    "--chosen": "var(--mantine-color-gray-2)",
    "--card": "var(--mantine-color-white)",
    "--cash": "#5266eb",
    "--accrual": "#d9652a",
    "--urgent": "var(--mantine-color-orange-8)",
  },
  dark: {
    "--mantine-color-error": "#f59a9a",
    "--hairline": "var(--mantine-color-dark-5)",
    "--sunken": "var(--mantine-color-dark-8)",
    "--chosen": "var(--mantine-color-dark-5)",
    "--card": "var(--mantine-color-dark-6)",
    "--cash": "#7a8cf5",
    "--accrual": "#c9632f",
    "--urgent": "var(--mantine-color-orange-3)",
  },
});

/** How everything looks. In a test nothing moves, and what opens is there at once. */
export function Look({ env = "default", children }: { env?: "default" | "test"; children: ReactNode }) {
  return (
    <MantineProvider theme={theme} cssVariablesResolver={variables} defaultColorScheme="auto" env={env}>
      {children}
    </MantineProvider>
  );
}
