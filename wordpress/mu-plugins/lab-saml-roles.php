<?php
/**
 * Plugin Name: Lab SAML roles
 * Description: Sets each SSO user's WordPress role from the Entra app role, at every login.
 *
 * Install in wp-content/mu-plugins/ so it can't be switched off from the web page.
 */

defined( 'ABSPATH' ) || exit;

const LAB_SAML_ROLE_CLAIM = 'http://schemas.microsoft.com/ws/2008/06/identity/claims/role';

/**
 * Highest allowed role in the claim. Anything missing or unknown is a subscriber.
 * Administrator is left out on purpose: Entra can never create a WordPress admin.
 */
function lab_saml_role( $attributes ) {
	$sent = isset( $attributes[ LAB_SAML_ROLE_CLAIM ] ) ? (array) $attributes[ LAB_SAML_ROLE_CLAIM ] : array();
	return in_array( 'editor', $sent, true ) ? 'editor' : 'subscriber';
}

// First login: the plugin is about to create the user.
add_filter(
	'wp_saml_auth_insert_user',
	function ( $user_args, $attributes ) {
		$user_args['role'] = lab_saml_role( $attributes );
		return $user_args;
	},
	10,
	2
);

// Later logins: follow the claim, so someone who changes team loses the old role.
add_action(
	'wp_saml_auth_existing_user_authenticated',
	function ( $user, $attributes ) {
		if ( in_array( 'administrator', (array) $user->roles, true ) ) {
			return; // Never touch the emergency admin account.
		}
		$role = lab_saml_role( $attributes );
		if ( array( $role ) !== array_values( (array) $user->roles ) ) {
			$user->set_role( $role );
		}
	},
	10,
	2
);
