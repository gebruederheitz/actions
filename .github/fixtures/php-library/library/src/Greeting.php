<?php

declare(strict_types=1);

namespace Fixture\PhpLibrary;

final class Greeting
{
    public static function to(string $name): string
    {
        return sprintf('Hello, %s!', $name);
    }
}
