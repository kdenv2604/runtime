#include <dlfcn.h>
#include <stdio.h>

int main(int argc, char **argv)
{
    if (argc < 2)
        return 2;

    for (int index = 1; index < argc; ++index) {
        void *library = dlopen(argv[index], RTLD_NOW | RTLD_LOCAL);
        if (library == NULL) {
            fprintf(stderr, "%s: %s\n", argv[index], dlerror());
            return 1;
        }

        if (dlclose(library) != 0) {
            fprintf(stderr, "%s: %s\n", argv[index], dlerror());
            return 1;
        }

        printf("LOADED %s\n", argv[index]);
    }

    return 0;
}
