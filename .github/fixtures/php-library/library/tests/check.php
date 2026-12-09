<?php

declare(strict_types=1);

// The fixture library's whole test suite.

use Composer\InstalledVersions;
use Fixture\PhpLibrary\Greeting;

require __DIR__ . '/../vendor/autoload.php';

if (Greeting::to('world') !== 'Hello, world!') {
    fwrite(STDERR, "Greeting::to() is broken.\n");
    exit(1);
}

// psr/log stands in for WordPress in the self-test's version switch.
printf(
    "PHP %s, psr/log %s: ok\n",
    PHP_VERSION,
    InstalledVersions::getPrettyVersion('psr/log'),
);
