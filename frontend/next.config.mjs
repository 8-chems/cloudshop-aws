/** @type {import('next').NextConfig} */
const nextConfig = {
  output: "standalone",
  // In local `npm run dev` (and as a fallback) proxy /api to FastAPI.
  // In Docker/AWS, Nginx routes /api straight to the backend container.
  async rewrites() {
    const target = process.env.API_INTERNAL_URL || "http://localhost:8000";
    return [{ source: "/api/:path*", destination: `${target}/api/:path*` }];
  },
};

export default nextConfig;
