<?php
/**
 * Plugin Name: Capuccino Cafe – katalog wydania motywu
 * Description: Resolves the child theme before WordPress includes any of its PHP files.
 */
defined('ABSPATH') || exit;

function capucafe_release_directory(string $directory, string $stylesheet): string
{
    if ($stylesheet !== 'capucafe_wp_template' || $directory !== WP_CONTENT_DIR . '/themes/' . $stylesheet) {
        return $directory;
    }

    // One immutable path per request, including requests spanning a symlink switch.
    static $pinned;
    if (isset($pinned)) {
        return $pinned;
    }
    clearstatcache(true, $directory);
    $root = realpath(dirname(ABSPATH) . '/.capucafe-releases');
    $path = realpath($directory);
    if (!$root || !$path || dirname($path) !== $root ||
        !preg_match('/^\d{8}T\d{6}Z-[a-f0-9]{40}$/D', basename($path))) {
        return $directory;
    }
    return $pinned = $path;
}
add_filter('stylesheet_directory', 'capucafe_release_directory', 10, 2);

// Let WooCommerce store its template paths relative to the selected release.
add_filter('woocommerce_get_path_define_tokens', static function ($tokens) {
    if (get_stylesheet() === 'capucafe_wp_template') {
        $tokens['CAPUCAFE_RELEASE'] = get_stylesheet_directory();
    }
    return $tokens;
});

function capucafe_loaded_release(string $directory, array $files): string
{
    $release = basename($directory);
    if (!preg_match('/^\d{8}T\d{6}Z-[a-f0-9]{40}$/D', $release)) {
        return '';
    }
    $required = ['functions.php', 'header.php', 'headers/header-shop.php', 'footer.php'];
    foreach ($files as $file) {
        if (str_starts_with($file, dirname($directory) . '/') && !str_starts_with($file, $directory . '/')) {
            return '';
        }
    }
    foreach ($required as $file) {
        if (!in_array($directory . '/' . $file, $files, true)) {
            return '';
        }
    }
    return $release;
}

// Never echo request data or server paths. Confirm the files PHP actually executed.
add_action('wp_footer', static function () {
    if (!isset($_GET['capucafe_deploy']) || !is_string($_GET['capucafe_deploy']) ||
        !preg_match('/^[a-f0-9]{32}$/D', $_GET['capucafe_deploy'])) {
        return;
    }
    $release = capucafe_loaded_release(get_stylesheet_directory(), get_included_files());
    if ($release !== '') {
        echo '<!-- capucafe-release:' . $release . ' -->';
    }
}, PHP_INT_MAX);
