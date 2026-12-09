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

// The self-test reads this line to check the row's PHP and WordPress versions.
printf(
    "PHP %s, WordPress %s: ok\n",
    PHP_VERSION,
    InstalledVersions::getPrettyVersion('johnpbloch/wordpress-core'),
);
