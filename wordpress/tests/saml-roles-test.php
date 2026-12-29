<?php
/**
 * Runs the role plugin's real hooks with made-up claims.
 * Usage on the server: sudo -u www-data php saml-roles-test.php /var/www/wordpress
 * Creates one temporary user and deletes it at the end.
 */
$_SERVER['HTTP_HOST'] = 'localhost';
$_SERVER['HTTPS']     = 'on';
require rtrim( $argv[1], '/' ) . '/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/user.php';

$failed = 0;
function check( $name, $want, $got ) {
	global $failed;
	$ok = $want === $got;
	$failed += $ok ? 0 : 1;
	echo ( $ok ? 'PASS' : 'FAIL' ) . "  $name (want $want, got $got)\n";
}
function claim( ...$roles ) {
	return $roles ? array( LAB_SAML_ROLE_CLAIM => $roles ) : array();
}
function new_role( $attributes ) {
	return apply_filters( 'wp_saml_auth_insert_user', array( 'role' => 'subscriber' ), $attributes )['role'];
}

check( 'new user, editor claim', 'editor', new_role( claim( 'editor' ) ) );
check( 'new user, subscriber claim', 'subscriber', new_role( claim( 'subscriber' ) ) );
check( 'new user, no claim', 'subscriber', new_role( claim() ) );
check( 'new user, administrator claim', 'subscriber', new_role( claim( 'administrator' ) ) );
check( 'new user, unknown claim', 'subscriber', new_role( claim( 'something-else' ) ) );

$id = wp_insert_user(
	array(
		'user_login' => 'role-test-' . wp_generate_password( 8, false ),
		'user_pass'  => wp_generate_password( 32 ),
		'role'       => 'subscriber',
	)
);
$login = function ( $attributes ) use ( $id ) {
	do_action( 'wp_saml_auth_existing_user_authenticated', new WP_User( $id ), $attributes );
	return implode( ',', ( new WP_User( $id ) )->roles );
};
check( 'joins Marketing', 'editor', $login( claim( 'editor' ) ) );
check( 'leaves Marketing', 'subscriber', $login( claim( 'subscriber' ) ) );
check( 'claims administrator', 'subscriber', $login( claim( 'administrator' ) ) );
( new WP_User( $id ) )->set_role( 'administrator' );
check( 'emergency admin is untouched', 'administrator', $login( claim( 'subscriber' ) ) );
wp_delete_user( $id );

echo $failed ? "$failed FAILED\n" : "ALL PASSED\n";
exit( $failed ? 1 : 0 );
