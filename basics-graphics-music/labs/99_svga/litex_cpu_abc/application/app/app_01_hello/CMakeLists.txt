add_executable(app_01_hello
    main.cpp
)

litex_prepare_app(app_01_hello)

add_custom_command(TARGET app_01_hello POST_BUILD
    COMMAND python3 "${CMAKE_CURRENT_SOURCE_DIR}/cmakemkhex.py"
            "$<TARGET_FILE_DIR:app_01_hello>/app_01_hello.bin"
            "${CMAKE_CURRENT_SOURCE_DIR}/app_01_hello.hex"
    VERBATIM
)
