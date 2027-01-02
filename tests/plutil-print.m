/*
 * Copyright (C) 2027 Lubos Dolezel
 *
 * "plutil -p". The expected output is what /usr/bin/plutil of macOS 26.7.3 prints, so the test runs there too.
 */

#import <Foundation/Foundation.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

extern char** environ;

static int failures;
static char directory[] = "/tmp/plutil-print-XXXXXX";

static void write_file(const char* path, const char* contents)
{
	FILE* file = fopen(path, "w");
	fputs(contents, file);
	fclose(file);
}

/* Runs plutil with ARGUMENTS and returns its exit status, with its standard output in OUTPUT. */
static int run(const char* const arguments[], char* output, size_t size)
{
	int descriptors[2];
	posix_spawn_file_actions_t actions;
	pid_t pid;
	int status = -1;
	size_t used = 0;
	ssize_t got;

	output[0] = '\0';
	if (pipe(descriptors) != 0)
		return -1;
	posix_spawn_file_actions_init(&actions);
	posix_spawn_file_actions_adddup2(&actions, descriptors[1], STDOUT_FILENO);
	posix_spawn_file_actions_addclose(&actions, descriptors[0]);
	int spawned = posix_spawn(&pid, "/usr/bin/plutil", &actions, NULL, (char* const*) arguments, environ);
	posix_spawn_file_actions_destroy(&actions);
	close(descriptors[1]);
	if (spawned == 0) {
		while (used + 1 < size && (got = read(descriptors[0], output + used, size - 1 - used)) > 0)
			used += got;
		output[used] = '\0';
		waitpid(pid, &status, 0);
		status = WIFEXITED(status) ? WEXITSTATUS(status) : -1;
	}
	close(descriptors[0]);
	return status;
}

static void check(const char* label, const char* contents, const char* expected)
{
	char path[256], output[4096];
	snprintf(path, sizeof(path), "%s/input", directory);
	write_file(path, contents);
	const char* const arguments[] = {"plutil", "-p", path, NULL};
	int status = run(arguments, output, sizeof(output));
	if (status != 0 || strcmp(output, expected) != 0) {
		printf("FAIL %s: status %d, output:\n%s", label, status, output);
		failures++;
	}
	unlink(path);
}

#define PLIST(body) "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\">" body "</plist>"

int main(void)
{
	mkdir("/tmp", 0777);
	if (!mkdtemp(directory))
		return 1;

	check("nesting",
		PLIST("<dict><key>b</key><true/><key>a</key><array><integer>1</integer><real>1.5</real>"
			"<string>x \"q\" \\ z</string><dict/><array/></array><key>Z</key><dict><key>k</key><false/></dict>"
			"<key>u</key><string>\xc3\xa9\xe2\x82\xac</string></dict>"),
		"{\n  \"a\" => [\n    0 => 1\n    1 => 1.5\n    2 => \"x \"q\" \\ z\"\n    3 => {\n    }\n"
		"    4 => [\n    ]\n  ]\n  \"b\" => true\n  \"u\" => \"\xc3\xa9\xe2\x82\xac\"\n"
		"  \"Z\" => {\n    \"k\" => false\n  }\n}\n");

	check("key order",
		"{\"b\":1,\"a10\":1,\"a2\":1,\"A\":1,\"a\":1,\"_x\":1,\"1\":1,\"10\":1,\"2\":1,\"f\":1,\"E\":1,\"e\":1,"
		"\"a b\":1,\"a-b\":1,\"ab\":1,\"\":1}",
		"{\n  \"\" => 1\n  \"_x\" => 1\n  \"1\" => 1\n  \"2\" => 1\n  \"10\" => 1\n  \"a\" => 1\n  \"A\" => 1\n"
		"  \"a b\" => 1\n  \"a-b\" => 1\n  \"a2\" => 1\n  \"a10\" => 1\n  \"ab\" => 1\n  \"b\" => 1\n"
		"  \"e\" => 1\n  \"E\" => 1\n  \"f\" => 1\n}\n");

	check("numbers",
		PLIST("<array><real>1.0</real><real>0.30000000000000004</real><real>1.5e-7</real><real>123456789.125</real>"
			"<real>1e16</real><real>-0.0</real><integer>-9223372036854775808</integer></array>"),
		"[\n  0 => 1\n  1 => 0.3\n  2 => 1.5e-07\n  3 => 123456789.125\n  4 => 1e+16\n  5 => -0\n"
		"  6 => -9223372036854775808\n]\n");

	check("data and dates",
		PLIST("<array><data></data><data>AAECAwQ=</data><data>AAECAwQFBgcICQoLDA0ODxAREhMUFRYX</data>"
			"<data>AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGA==</data><date>1969-07-20T20:17:40Z</date>"
			"<date>2020-01-02T03:04:05Z</date></array>"),
		"[\n  0 => {length = 0, bytes = 0x}\n  1 => {length = 5, bytes = 0x0001020304}\n"
		"  2 => {length = 24, bytes = 0x000102030405060708090a0b0c0d0e0f1011121314151617}\n"
		"  3 => {length = 25, bytes = 0x000102030405060708090a0b0c0d0e0f ... 1112131415161718}\n"
		"  4 => 1969-07-20 20:17:40 +0000\n  5 => 2020-01-02 03:04:05 +0000\n]\n");

	check("scalar string", PLIST("<string>top</string>"), "\"top\"\n");
	check("scalar integer", PLIST("<integer>7</integer>"), "7\n");
	check("empty dictionary", PLIST("<dict/>"), "{\n}\n");
	check("null", "{\"n\":null}", "{\n  \"n\" => <null>\n}\n");

	char output[4096], first[256], second[256];
	snprintf(first, sizeof(first), "%s/first", directory);
	snprintf(second, sizeof(second), "%s/second", directory);
	write_file(first, PLIST("<integer>1</integer>"));
	write_file(second, PLIST("<integer>2</integer>"));
	const char* const both[] = {"plutil", "-p", "--", first, second, NULL};
	if (run(both, output, sizeof(output)) != 0 || strcmp(output, "1\n2\n") != 0) {
		printf("FAIL two files\n");
		failures++;
	}
	const char* const none[] = {"plutil", "-p", NULL};
	if (run(none, output, sizeof(output)) != 1) {
		printf("FAIL no files: not status 1\n");
		failures++;
	}
	unlink(first);
	const char* const missing[] = {"plutil", "-p", first, second, NULL};
	int status = run(missing, output, sizeof(output));
	if (status != 1 || !strstr(output, "2\n")) {
		printf("FAIL missing file: status %d\n", status);
		failures++;
	}
	unlink(second);
	rmdir(directory);

	printf("%s: plutil -p\n", failures ? "FAIL" : "PASS");
	return failures != 0;
}
