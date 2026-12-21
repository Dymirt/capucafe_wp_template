<?php
declare(strict_types=1);
if (PHP_SAPI !== 'cli' || defined('ABSPATH')) {
    exit(1);
}

$base = sys_get_temp_dir() . '/capucafe-' . bin2hex(random_bytes(8));
define('ABSPATH', "$base/public_html/");
define('WP_CONTENT_DIR', ABSPATH . 'wp-content');
function add_filter(...$args) {}
function add_action(...$args) {}
require __DIR__ . '/../scripts/deploy/capucafe-release.php';

function check_release(bool $ok, string $test): void
{
    if (!$ok) {
        throw new RuntimeException("FAILED: $test");
    }
    echo "PASS: $test\n";
}

$themes = WP_CONTENT_DIR . '/themes';
$slug = 'capucafe_wp_template';
$link = "$themes/$slug";
$root = "$base/.capucafe-releases";
$first = '20261221T122856Z-' . str_repeat('a', 40);
$second = '20261221T124856Z-' . str_repeat('b', 40);
mkdir($themes, 0700, true);
mkdir("$root/$first", 0700, true);
mkdir("$root/$second", 0700);
try {
    symlink($themes, $link);
    check_release(capucafe_release_directory($link, $slug) === $link, 'ignore targets outside release root');
    unlink($link);
    symlink("$root/$first", $link);
    $active = realpath("$root/$first");
    check_release(capucafe_release_directory($link, $slug) === $active, 'resolve unique physical theme directory');
    symlink("$root/$second", "$link.next");
    rename("$link.next", $link);
    check_release(capucafe_release_directory($link, $slug) === $active, 'request stays on one release after switch');
    check_release(capucafe_release_directory($themes . '/other', 'other') === $themes . '/other', 'unrelated theme untouched');
    $included = ["$active/functions.php", "$active/header.php", "$active/headers/header-shop.php", "$active/footer.php"];
    check_release(capucafe_loaded_release($active, $included) === $first, 'consistent included files');
    $included[] = dirname($active) . "/$second/inc/functions/menu.php";
    check_release(capucafe_loaded_release($active, $included) === '', 'mixed module versions');
    array_pop($included);
    $included[1] = dirname($active) . "/$second/header.php";
    check_release(capucafe_loaded_release($active, $included) === '', 'stale header with current functions');
    unset($included[1]);
    check_release(capucafe_loaded_release($active, $included) === '', 'missing child header');
} finally {
    foreach ([$link, "$link.next"] as $file) {
        if (is_link($file)) unlink($file);
    }
    foreach ([$themes, WP_CONTENT_DIR, rtrim(ABSPATH, '/'), "$root/$first", "$root/$second", $root, $base] as $dir) {
        rmdir($dir);
    }
}
