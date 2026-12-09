<?php

declare(strict_types=1);

namespace Gebruederheitz\WpTestSupport\Sqlite;

/**
 * The part of wp-test-support's SqliteIntegration that the test workflow
 * relies on: VERSION and SHA256 for the cache key, and directory(), which
 * returns the extracted plugin and creates it on a cache miss. Instead of
 * downloading the plugin, this stub writes its two required files and
 * records which job created them.
 */
final readonly class SqliteIntegration
{
    public const string VERSION = '0.0.0-stub';

    public const string SHA256 = '0000000000000000000000000000000000000000000000000000000000000000';

    public function __construct(private string $cacheDirectory)
    {
    }

    public function directory(): string
    {
        $target = $this->cacheDirectory . '/sqlite-database-integration-' . self::VERSION;

        if (is_file($target . '/db.copy') && is_file($target . '/wp-includes/sqlite/db.php')) {
            return $target;
        }

        if (!is_dir($target . '/wp-includes/sqlite') && !mkdir($target . '/wp-includes/sqlite', 0777, true)) {
            throw new \RuntimeException("Could not create $target.");
        }

        file_put_contents($target . '/db.copy', "<?php\n// {SQLITE_IMPLEMENTATION_FOLDER_PATH} {SQLITE_PLUGIN}\n");
        file_put_contents($target . '/wp-includes/sqlite/db.php', "<?php\n");
        file_put_contents($target . '/created-by', (string) getenv('GITHUB_RUN_ID') . "\n");

        return $target;
    }
}
