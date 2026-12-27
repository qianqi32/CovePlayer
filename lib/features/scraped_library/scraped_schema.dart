Future<void> createScrapedSchema(Future<void> Function(String) execute) async {
  for (final statement in const [
    'CREATE TABLE IF NOT EXISTS scraped_libraries(id TEXT PRIMARY KEY,payload TEXT NOT NULL)',
    'CREATE TABLE IF NOT EXISTS scraped_works(id TEXT PRIMARY KEY,library_id TEXT NOT NULL,payload TEXT NOT NULL)',
    'CREATE INDEX IF NOT EXISTS scraped_work_library ON scraped_works(library_id)',
    'CREATE TABLE IF NOT EXISTS scraped_files(id TEXT PRIMARY KEY, library_id TEXT NOT NULL,work_id TEXT NOT NULL,source_path TEXT NOT NULL,payload TEXT NOT NULL, UNIQUE(library_id,source_path))',
    'CREATE INDEX IF NOT EXISTS scraped_file_work ON scraped_files(work_id)',
    'CREATE TABLE IF NOT EXISTS scraped_folder_rules(library_id TEXT NOT NULL,folder_path TEXT NOT NULL,payload TEXT NOT NULL, PRIMARY KEY(library_id,folder_path)) WITHOUT ROWID',
  ]) {
    await execute(statement);
  }
}
