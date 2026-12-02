/** Ranh giới tầng — AGENTS.md mục 1-5 */
module.exports = {
  forbidden: [
    {
      name: 'domain-thuan',
      comment: 'features/*/domain không import next, react, @supabase/*',
      severity: 'error',
      from: { path: '^src/features/[^/]+/domain' },
      to: { path: '(^|/)node_modules/(next|react|react-dom|@supabase)(/|$)' },
    },
    {
      name: 'feature-qua-index',
      comment: 'Feature khác chỉ import qua src/features/<feature>/index.ts (client-safe) hoặc server.ts (chỉ chạy ở máy chủ)',
      severity: 'error',
      from: { path: '^src/features/([^/]+)/' },
      to: { path: '^src/features/([^/]+)/(?!(index|server)\.ts$)', pathNot: '^src/features/$1/' },
    },
    {
      name: 'app-qua-index',
      comment: 'src/app chỉ import feature qua index.ts hoặc server.ts',
      severity: 'error',
      from: { path: '^src/app/' },
      to: { path: '^src/features/[^/]+/(?!(index|server)\.ts$)' },
    },
    {
      name: 'components-khong-data',
      comment: 'components không import data/',
      severity: 'error',
      from: { path: '^src/features/[^/]+/components' },
      to: { path: '^src/features/[^/]+/data' },
    },
    {
      name: 'data-khong-react',
      comment: 'data/ không import react',
      severity: 'error',
      from: { path: '^src/features/[^/]+/data' },
      to: { path: '(^|/)node_modules/(react|react-dom)(/|$)' },
    },
    {
      name: 'admin-chi-o-lib',
      comment: 'Secret key chỉ import từ src/lib/supabase/admin.ts bởi server code của auth',
      severity: 'error',
      from: { path: '^src/(app|shared|features/(?!auth/))' },
      to: { path: '^src/lib/supabase/admin\.ts$' },
    },
  ],
  options: { parser: 'swc', tsConfig: { fileName: 'tsconfig.json' }, doNotFollow: { path: 'node_modules' } },
}
