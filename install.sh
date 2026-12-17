#!/bin/sh

set -e

# Link to files in this repo, wherever the script is run from.
repo=$(cd "$(dirname "$0")" && pwd)

install_home_files() {
	for file in zshrc zprofile tmux.conf; do
		destfile="${HOME}/.${file}"

		if [ -f "${destfile}" ] || [ -L "${destfile}" ]; then
			echo "${destfile} already exists. removing."
			rm "${destfile}"
		fi
		echo "creating symlink for '${destfile}'"
		ln -s "${repo}/${file}" "${destfile}"
	done
}

install_bin_files() {
	destdir="${HOME}/bin"
	mkdir -p "${destdir}"

	for file in "${repo}/bin/"*; do
		destfile="${HOME}/bin/$(basename "${file}")"
			if [ -f "${destfile}" ] || [ -L "${destfile}" ];  then
				echo "${destfile} already exists. removing."
				rm "${destfile}";
			fi
		ln -s "${file}" "${destfile}"
	done
}

install_config_dirs() {
	mkdir -p "${HOME}/.config"
	cp -R "${repo}/config/." "${HOME}/.config/"
}

install_home_files;
install_bin_files;
