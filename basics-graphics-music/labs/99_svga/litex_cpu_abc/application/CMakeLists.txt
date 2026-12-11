cmake_minimum_required(VERSION 3.20)

# Каталог проекта процессора и имя SoC.
# Программы собираются против уже собранного ПО SoC:
#   ${LITEX_CPU_DIR}/build/${LITEX_SOC_NAME}/software
set(LITEX_CPU_DIR "${CMAKE_CURRENT_LIST_DIR}/../litex" CACHE PATH
    "Каталог проекта процессора")
set(LITEX_SOC_NAME "litex_soc_m2" CACHE STRING
    "Имя SoC (каталог build/<имя>)")

if(NOT IS_ABSOLUTE "${LITEX_CPU_DIR}")
    get_filename_component(LITEX_CPU_DIR "${LITEX_CPU_DIR}" ABSOLUTE
        BASE_DIR "${CMAKE_CURRENT_LIST_DIR}")
endif()

set(LITEX_SW_DIR "${LITEX_CPU_DIR}/build/${LITEX_SOC_NAME}/software")
set(LITEX_VARIABLES_MAK "${LITEX_SW_DIR}/include/generated/variables.mak")
if(NOT EXISTS "${LITEX_VARIABLES_MAK}")
    message(FATAL_ERROR
        "Нет ${LITEX_VARIABLES_MAK}. Соберите SoC ${LITEX_SOC_NAME} в ${LITEX_CPU_DIR}.")
endif()

file(STRINGS "${LITEX_VARIABLES_MAK}" _litex_mak_lines)
foreach(_litex_mak_line IN LISTS _litex_mak_lines)
    if(_litex_mak_line MATCHES "^([A-Za-z_][A-Za-z0-9_]*)=(.*)$")
        string(STRIP "${CMAKE_MATCH_2}" _litex_mak_value)
        set(LITEX_MK_${CMAKE_MATCH_1} "${_litex_mak_value}")
    endif()
endforeach()

set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR riscv)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)
set(CMAKE_C_COMPILER "${LITEX_MK_TRIPLE}-gcc")
set(CMAKE_CXX_COMPILER "${LITEX_MK_TRIPLE}-g++")
set(CMAKE_ASM_COMPILER "${LITEX_MK_TRIPLE}-gcc")
set(CMAKE_OBJCOPY "${LITEX_MK_TRIPLE}-objcopy" CACHE FILEPATH "objcopy для сырого образа" FORCE)

separate_arguments(LITEX_CPUFLAGS NATIVE_COMMAND "${LITEX_MK_CPUFLAGS}")
string(JOIN " " LITEX_CPUFLAGS_STR ${LITEX_CPUFLAGS})

# Общие флаги компилятора. -nostdlib только на линковке.
set(LITEX_COMMON_FLAGS
    "${LITEX_CPUFLAGS_STR} -Os -g3 -no-pie -fomit-frame-pointer -Wall -fno-builtin -fno-stack-protector -ffunction-sections -fdata-sections -U_FORTIFY_SOURCE -D_FORTIFY_SOURCE=0")
set(CMAKE_C_FLAGS "${LITEX_COMMON_FLAGS}" CACHE STRING "" FORCE)
set(CMAKE_CXX_FLAGS "${LITEX_COMMON_FLAGS} -ffreestanding -fno-exceptions -fno-rtti -nostdinc++" CACHE STRING "" FORCE)
set(CMAKE_ASM_FLAGS "${LITEX_CPUFLAGS_STR}" CACHE STRING "" FORCE)
set(CMAKE_C_STANDARD_LIBRARIES "" CACHE STRING "" FORCE)
set(CMAKE_CXX_STANDARD_LIBRARIES "" CACHE STRING "" FORCE)
set(CMAKE_EXE_LINKER_FLAGS "" CACHE STRING "" FORCE)

project(litex_apps LANGUAGES C CXX ASM)

# Каталоги libstdc++, чтобы include_next из них находил picolibc, а не newlib.
execute_process(
    COMMAND ${CMAKE_CXX_COMPILER} ${LITEX_CPUFLAGS} -E -x c++ - -v
    INPUT_FILE /dev/null
    OUTPUT_VARIABLE _litex_cxx_inc_out
    ERROR_VARIABLE _litex_cxx_inc_err
    RESULT_VARIABLE _litex_cxx_inc_rc
)
if(NOT _litex_cxx_inc_rc EQUAL 0)
    message(FATAL_ERROR "Не удалось получить системные include C++: ${_litex_cxx_inc_err}")
endif()
set(LITEX_CXX_SYSTEM_INCLUDE_DIRS "")
set(_litex_in_search OFF)
string(REPLACE "\n" ";" _litex_cxx_inc_lines "${_litex_cxx_inc_err}")
foreach(_litex_inc_line IN LISTS _litex_cxx_inc_lines)
    if(_litex_inc_line MATCHES "search starts here:")
        set(_litex_in_search ON)
    elseif(_litex_inc_line MATCHES "End of search list")
        set(_litex_in_search OFF)
    elseif(_litex_in_search AND _litex_inc_line MATCHES "/include/c\\+\\+/")
        string(STRIP "${_litex_inc_line}" _litex_inc_line)
        list(APPEND LITEX_CXX_SYSTEM_INCLUDE_DIRS "${_litex_inc_line}")
    endif()
endforeach()

set(LITEX_BUILDINC_DIR "${LITEX_MK_BUILDINC_DIRECTORY}")
set(LITEX_LINKER_SCRIPT "${CMAKE_CURRENT_LIST_DIR}/cmake/app.ld")

add_library(litex_crt0 OBJECT "${LITEX_MK_CPU_DIRECTORY}/crt0.S")
target_include_directories(litex_crt0 PRIVATE "${LITEX_MK_CPU_DIRECTORY}")

# Код, .data, .bss и стек лежат в одном main_ram.
# Скрипт линкера ищет generated/regions.ld в каталоге include SoC.
function(litex_prepare_app target)
    set_target_properties(${target} PROPERTIES
        CXX_STANDARD 17
        CXX_STANDARD_REQUIRED YES
        CXX_EXTENSIONS OFF
        SUFFIX ".elf"
        LINK_DEPENDS "${LITEX_LINKER_SCRIPT}"
    )

    set(_litex_app_includes
        "-I${LITEX_MK_LIBBASE_DIRECTORY}"
        "-I${LITEX_MK_SOC_DIRECTORY}/software/include"
        "-I${LITEX_MK_SOC_DIRECTORY}/software/include/basec++"
        "-I${LITEX_MK_SOC_DIRECTORY}/software"
        "-I${LITEX_BUILDINC_DIR}"
        "-I${LITEX_SW_DIR}/libc"
        "-I${LITEX_MK_CPU_DIRECTORY}"
    )
    set(_litex_cxx_isystem "")
    foreach(_litex_cxx_dir IN LISTS LITEX_CXX_SYSTEM_INCLUDE_DIRS)
        list(APPEND _litex_cxx_isystem "-isystem" "${_litex_cxx_dir}")
    endforeach()
    list(APPEND _litex_cxx_isystem "-isystem" "${LITEX_MK_PICOLIBC_DIRECTORY}/libc/include")

    target_compile_options(${target} PRIVATE
        "$<$<COMPILE_LANGUAGE:C>:${_litex_app_includes};-isystem;${LITEX_MK_PICOLIBC_DIRECTORY}/libc/include>"
        "$<$<COMPILE_LANGUAGE:CXX>:${_litex_app_includes};${_litex_cxx_isystem}>"
    )

    target_sources(${target} PRIVATE $<TARGET_OBJECTS:litex_crt0>)
    add_dependencies(${target} litex_crt0)

    target_link_options(${target} PRIVATE
        -nostdlib
        -nodefaultlibs
        -Wl,--no-dynamic-linker
        -Wl,--build-id=none
        -Wl,--gc-sections
        -Wl,-N
        "-Wl,-L,${LITEX_BUILDINC_DIR}"
        "-Wl,-T,${LITEX_LINKER_SCRIPT}"
    )

    # Архивы идут после объектных файлов: CMake кладёт LINK_LIBRARIES в конец строки.
    target_link_libraries(${target} PRIVATE
        -Wl,--start-group
        "${LITEX_SW_DIR}/libc/libc.a"
        "${LITEX_SW_DIR}/libbase/libbase.a"
        "${LITEX_SW_DIR}/libcompiler_rt/libcompiler_rt.a"
        -Wl,--end-group
    )

    add_custom_command(TARGET ${target} POST_BUILD
        COMMAND "${CMAKE_OBJCOPY}" -O binary
                "$<TARGET_FILE:${target}>"
                "$<TARGET_FILE_DIR:${target}>/${target}.bin"
        COMMAND "${CMAKE_COMMAND}" -E echo
                "Образ для RAM: $<TARGET_FILE_DIR:${target}>/${target}.bin (адрес 0x00000000)"
        VERBATIM
    )
endfunction()

file(GLOB _litex_app_lists CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/app/*/CMakeLists.txt")
foreach(_litex_app_list IN LISTS _litex_app_lists)
    get_filename_component(_litex_app_dir "${_litex_app_list}" DIRECTORY)
    add_subdirectory("${_litex_app_dir}")
endforeach()
