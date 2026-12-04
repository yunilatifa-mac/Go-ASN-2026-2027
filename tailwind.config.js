/** @type {import('tailwindcss').Config} */
export default {
  content: ["./index.html", "./src/**/*.{ts,tsx}"],
  theme: {
    extend: {
      colors: {
        navy: { DEFAULT: "#142B4A", 50: "#EEF2F7", 100: "#D5DEEA", 700: "#1C3A63", 800: "#142B4A", 900: "#0D1D33" },
        royal: { DEFAULT: "#2563EB", 50: "#EFF4FF", 100: "#DBE6FE", 600: "#2563EB", 700: "#1D4ED8" },
        gold: { DEFAULT: "#EAB54A", 50: "#FDF7E9", 100: "#FAEBC6", 600: "#D99E28", 700: "#B07D17" },
        canvas: "#F4F7FB",
      },
      fontFamily: { sans: ['"Plus Jakarta Sans"', "Inter", "system-ui", "sans-serif"] },
      boxShadow: { soft: "0 1px 2px rgba(20,43,74,.06), 0 4px 16px rgba(20,43,74,.06)" },
      borderRadius: { xl2: "1.25rem" },
    },
  },
  plugins: [],
};
